import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/services/app_storage.dart';

class _UploadException implements Exception {
  final int statusCode;
  final String message;

  const _UploadException(this.statusCode, this.message);
}

class _PartWriteResult {
  final int byteCount;
  final bool tooLarge;

  const _PartWriteResult({required this.byteCount, required this.tooLarge});
}

class MobileUploadServer {
  MobileUploadServer({
    this.maxFileBytes = 15 * 1024 * 1024,
    this.maxFilesPerRequest = 8,
  });

  static const Set<String> _allowedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  final int maxFileBytes;
  final int maxFilesPerRequest;

  HttpServer? _server;
  Directory? _uploadDirectory;
  String? _token;

  Future<String> start({
    required void Function(String savedPath) onImageUploaded,
    InternetAddress? bindAddress,
    InternetAddress? advertisedAddress,
    int port = 0,
  }) async {
    await stop();

    final ip = advertisedAddress?.address ?? await _resolveLocalIp();
    if (ip == null) {
      throw Exception('No se pudo detectar una IP local de red.');
    }

    final token = _generateToken();
    final dataDirectory = await AppStorage.dataDirectory();
    final uploadDirectory = Directory(
      p.join(dataDirectory.path, 'upload_sessions', token),
    );
    await uploadDirectory.create(recursive: true);

    HttpServer? server;
    try {
      server = await HttpServer.bind(
        bindAddress ?? InternetAddress.anyIPv4,
        port,
      );
      _token = token;
      _uploadDirectory = uploadDirectory;
      _server = server;

      server.listen(
        (request) {
          _handleRequest(request, onImageUploaded);
        },
        onError: (_) {
          // El servidor se cierra al salir del formulario.
        },
      );
    } catch (_) {
      await server?.close(force: true);
      await _deleteDirectory(uploadDirectory);
      rethrow;
    }

    return 'http://$ip:${server.port}/?token=$token';
  }

  Future<void> stop() async {
    final server = _server;
    final uploadDirectory = _uploadDirectory;
    _server = null;
    _uploadDirectory = null;
    _token = null;

    if (server != null) {
      await server.close(force: true);
    }
    if (uploadDirectory != null) {
      await _deleteDirectory(uploadDirectory);
    }
  }

  Future<void> _handleRequest(
    HttpRequest request,
    void Function(String savedPath) onImageUploaded,
  ) async {
    try {
      final providedToken = request.uri.queryParameters['token'];
      if (_token == null ||
          providedToken == null ||
          !_constantTimeEquals(providedToken, _token!)) {
        if (request.method == 'GET' && request.uri.path == '/') {
          await _respondText(
            request.response,
            HttpStatus.forbidden,
            _sessionEndedHtml,
            contentType: ContentType.html,
          );
        } else if (request.uri.path == '/upload') {
          await _respondText(
            request.response,
            HttpStatus.forbidden,
            jsonEncode({
              'ok': false,
              'error': 'Enlace no válido o sesión finalizada.',
            }),
            contentType: ContentType.json,
          );
        } else {
          await _respondText(
            request.response,
            HttpStatus.forbidden,
            'Enlace no válido o sesión finalizada.',
          );
        }
        return;
      }

      if (request.method == 'GET' && request.uri.path == '/') {
        final html = _pageHtml.replaceAll('__TOKEN__', _token!);
        await _respondText(
          request.response,
          HttpStatus.ok,
          html,
          contentType: ContentType.html,
        );
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/upload') {
        final savedPaths = await _handleUpload(request);
        for (final path in savedPaths) {
          onImageUploaded(path);
        }
        await _respondText(
          request.response,
          HttpStatus.ok,
          jsonEncode({'ok': true, 'count': savedPaths.length}),
          contentType: ContentType.json,
        );
        return;
      }

      await _respondText(
        request.response,
        HttpStatus.notFound,
        'Ruta no encontrada',
      );
    } on _UploadException catch (error) {
      await _respondError(request, error.statusCode, error.message);
    } catch (_) {
      await _respondError(
        request,
        HttpStatus.internalServerError,
        'Error al procesar la solicitud',
      );
    }
  }

  Future<void> _respondError(
    HttpRequest request,
    int statusCode,
    String message,
  ) async {
    if (request.uri.path == '/upload') {
      await _respondText(
        request.response,
        statusCode,
        jsonEncode({'ok': false, 'error': message}),
        contentType: ContentType.json,
      );
      return;
    }
    await _respondText(request.response, statusCode, message);
  }

  Future<List<String>> _handleUpload(HttpRequest request) async {
    final contentType = request.headers.contentType;
    final boundary = contentType?.parameters['boundary'];
    if (contentType == null ||
        contentType.mimeType != 'multipart/form-data' ||
        boundary == null ||
        boundary.isEmpty) {
      throw const _UploadException(
        HttpStatus.badRequest,
        'Carga inválida: no hay boundary.',
      );
    }

    final uploadDirectory = _uploadDirectory;
    if (uploadDirectory == null) {
      throw const _UploadException(
        HttpStatus.serviceUnavailable,
        'La sesión de carga ya terminó.',
      );
    }

    final transformer = MimeMultipartTransformer(boundary);
    final parts = transformer.bind(request);
    final savedPaths = <String>[];
    final savedFiles = <File>[];
    _UploadException? uploadError;
    var fileCount = 0;

    try {
      await for (final part in parts) {
        final rawDisposition = part.headers['content-disposition'];
        if (uploadError != null || rawDisposition == null) {
          await part.drain<void>();
          continue;
        }

        final disposition = HeaderValue.parse(rawDisposition);
        final fileName = disposition.parameters['filename'];
        if (fileName == null || fileName.isEmpty) {
          await part.drain<void>();
          continue;
        }

        fileCount++;
        if (fileCount > maxFilesPerRequest) {
          uploadError = _UploadException(
            HttpStatus.badRequest,
            'Solo se permiten hasta $maxFilesPerRequest imágenes por carga.',
          );
          await part.drain<void>();
          continue;
        }

        final extension = p.extension(fileName).toLowerCase();
        if (!_allowedExtensions.contains(extension)) {
          uploadError = const _UploadException(
            HttpStatus.unsupportedMediaType,
            'Solo se permiten imágenes JPG, PNG o WebP.',
          );
          await part.drain<void>();
          continue;
        }

        final cleanName = _cleanFileName(fileName, extension);
        final outPath = p.join(
          uploadDirectory.path,
          '${DateTime.now().microsecondsSinceEpoch}_${savedFiles.length}_$cleanName',
        );
        final outFile = File(outPath);
        savedFiles.add(outFile);
        final writeResult = await _writePart(part, outFile);

        if (writeResult.tooLarge) {
          uploadError = const _UploadException(
            HttpStatus.requestEntityTooLarge,
            'Una imagen supera el tamaño máximo permitido.',
          );
          continue;
        }
        if (writeResult.byteCount == 0) {
          uploadError = const _UploadException(
            HttpStatus.badRequest,
            'Una de las imágenes está vacía.',
          );
          continue;
        }
        if (!await _hasValidImageSignature(outFile, extension)) {
          uploadError = const _UploadException(
            HttpStatus.unsupportedMediaType,
            'El archivo no parece ser una imagen JPG, PNG o WebP válida.',
          );
          continue;
        }
        savedPaths.add(outFile.path);
      }
    } catch (_) {
      for (final file in savedFiles) {
        await _deleteFile(file);
      }
      rethrow;
    }

    if (uploadError != null) {
      for (final file in savedFiles) {
        await _deleteFile(file);
      }
      throw uploadError;
    }

    if (savedPaths.isEmpty) {
      throw const _UploadException(
        HttpStatus.badRequest,
        'Selecciona al menos una imagen.',
      );
    }
    return savedPaths;
  }

  Future<_PartWriteResult> _writePart(
    Stream<List<int>> part,
    File destination,
  ) async {
    final sink = destination.openWrite();
    var sinkClosed = false;
    var size = 0;
    var tooLarge = false;

    try {
      await for (final chunk in part) {
        size += chunk.length;
        if (tooLarge) {
          continue;
        }
        if (size > maxFileBytes) {
          tooLarge = true;
          await sink.flush();
          await sink.close();
          sinkClosed = true;
          continue;
        }
        sink.add(chunk);
      }
      if (!sinkClosed) {
        await sink.flush();
        await sink.close();
        sinkClosed = true;
      }
    } catch (_) {
      if (!sinkClosed) {
        try {
          await sink.close();
        } catch (_) {
          // Ignorar errores secundarios al cerrar el archivo parcial.
        }
      }
      rethrow;
    }

    return _PartWriteResult(byteCount: size, tooLarge: tooLarge);
  }

  Future<bool> _hasValidImageSignature(File file, String extension) async {
    List<int> header;
    final randomAccessFile = await file.open();
    try {
      header = await randomAccessFile.read(12);
    } finally {
      await randomAccessFile.close();
    }

    switch (extension) {
      case '.jpg':
      case '.jpeg':
        return header.length >= 3 &&
            header[0] == 0xFF &&
            header[1] == 0xD8 &&
            header[2] == 0xFF;
      case '.png':
        return _startsWith(header, const [
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]);
      case '.webp':
        return header.length >= 12 &&
            String.fromCharCodes(header.sublist(0, 4)) == 'RIFF' &&
            String.fromCharCodes(header.sublist(8, 12)) == 'WEBP';
      default:
        return false;
    }
  }

  bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) {
      return false;
    }
    for (var index = 0; index < prefix.length; index++) {
      if (bytes[index] != prefix[index]) {
        return false;
      }
    }
    return true;
  }

  String _cleanFileName(String fileName, String extension) {
    var base = p.basenameWithoutExtension(fileName);
    base = base.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (base.isEmpty) {
      base = 'imagen';
    }
    if (base.length > 50) {
      base = base.substring(0, 50);
    }
    return '$base$extension';
  }

  Future<void> _respondText(
    HttpResponse response,
    int statusCode,
    String body, {
    ContentType? contentType,
  }) async {
    try {
      response.statusCode = statusCode;
      response.headers.contentType = contentType ?? ContentType.text;
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.headers.set('X-Content-Type-Options', 'nosniff');
      if (contentType?.mimeType == 'text/html') {
        response.headers.set('Referrer-Policy', 'no-referrer');
        response.headers.set(
          'Content-Security-Policy',
          "default-src 'none'; img-src blob: data:; "
              "style-src 'unsafe-inline'; script-src 'unsafe-inline'; "
              "connect-src 'self'; base-uri 'none'; form-action 'none'; "
              "frame-ancestors 'none'",
        );
      }
      response.write(body);
      await response.close();
    } catch (_) {
      // El cliente pudo haber cerrado la conexión antes de la respuesta.
    }
  }

  String _generateToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  bool _constantTimeEquals(String first, String second) {
    if (first.length != second.length) {
      return false;
    }
    var difference = 0;
    for (var index = 0; index < first.length; index++) {
      difference |= first.codeUnitAt(index) ^ second.codeUnitAt(index);
    }
    return difference == 0;
  }

  Future<void> _deleteFile(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Limpieza best-effort de archivos temporales.
    }
  }

  Future<void> _deleteDirectory(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // Limpieza best-effort de la carpeta temporal.
    }
  }

  Future<String?> _resolveLocalIp() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );

    final candidates = <String>[];
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback) {
          candidates.add(address.address);
        }
      }
    }
    if (candidates.isEmpty) {
      return null;
    }

    candidates.sort((a, b) => _ipPriority(a).compareTo(_ipPriority(b)));
    return candidates.first;
  }

  int _ipPriority(String address) {
    if (address.startsWith('192.168.')) {
      return 0;
    }
    if (address.startsWith('10.')) {
      return 1;
    }
    if (address.startsWith('172.')) {
      final second = int.tryParse(address.split('.').elementAt(1));
      if (second != null && second >= 16 && second <= 31) {
        return 2;
      }
    }
    return 3;
  }
}

const String _pageHtml = r'''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover" />
  <meta name="theme-color" content="#F5F7FA" />
  <meta name="color-scheme" content="light" />
  <title>TickX · Agregar fotos</title>
  <link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect width='64' height='64' rx='16' fill='%231D4ED8'/%3E%3Cpath d='M17 19h30v9H37v22h-10V28H17z' fill='%23fff'/%3E%3C/svg%3E" />
  <style>
    :root {
      --canvas: #F5F7FA;
      --canvas-subtle: #EDF1F7;
      --surface: #FFFFFF;
      --surface-muted: #F8FAFC;
      --ink: #0F172A;
      --ink-2: #475569;
      --ink-3: #64748B;
      --ink-subtle: #94A3B8;
      --border: #E2E8F0;
      --border-strong: #CBD5E1;
      --primary: #1D4ED8;
      --primary-hover: #1E40AF;
      --primary-soft: #EFF4FF;
      --primary-border: #BFDBFE;
      --primary-ink: #1E3A8A;
      --success: #15803D;
      --success-soft: #ECFDF3;
      --success-border: #A7F3D0;
      --success-ink: #14532D;
      --warning: #B45309;
      --warning-soft: #FFFBEB;
      --warning-border: #FDE68A;
      --warning-ink: #78350F;
      --danger: #BE123C;
      --danger-soft: #FEF2F2;
      --danger-border: #FECACA;
      --danger-ink: #7F1D1D;
      --shadow-card: 0 2px 8px rgba(15, 23, 42, .04);
    }

    * { box-sizing: border-box; }
    [hidden] { display: none !important; }
    html { -webkit-text-size-adjust: 100%; }
    body {
      margin: 0;
      min-height: 100vh;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      color: var(--ink);
      background-color: var(--canvas);
      background-image: radial-gradient(circle at 12% -8%, #E8F0FF 0, rgba(232, 240, 255, 0) 42%);
      background-repeat: no-repeat;
      -webkit-font-smoothing: antialiased;
    }
    button { font: inherit; }
    button, input { -webkit-tap-highlight-color: transparent; }
    button:focus-visible, input:focus-visible {
      outline: 3px solid rgba(29, 78, 216, .35);
      outline-offset: 2px;
    }
    svg { display: block; }

    .page { padding-bottom: 40px; }
    .page.has-upload-bar { padding-bottom: 128px; }

    .topbar {
      max-width: 540px;
      margin: 0 auto;
      padding: 20px 16px 0;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
    }
    .brand { display: flex; align-items: center; gap: 10px; }
    .brand-mark {
      width: 34px;
      height: 34px;
      display: grid;
      place-items: center;
      border-radius: 10px;
      background: var(--primary);
      color: #FFFFFF;
      font-size: 17px;
      font-weight: 800;
      box-shadow: 0 4px 10px rgba(29, 78, 216, .22);
    }
    .brand-name { font-size: 19px; font-weight: 800; letter-spacing: -.3px; }

    .session-chip {
      display: inline-flex;
      align-items: center;
      gap: 6px;
      padding: 6px 10px;
      border-radius: 999px;
      border: 1px solid var(--success-border);
      background: var(--success-soft);
      color: var(--success-ink);
      font-size: 12px;
      font-weight: 700;
      white-space: nowrap;
    }
    .session-chip .dot {
      width: 7px;
      height: 7px;
      border-radius: 50%;
      background: var(--success);
      box-shadow: 0 0 0 3px rgba(21, 128, 61, .12);
    }
    .session-chip.ended {
      border-color: var(--danger-border);
      background: var(--danger-soft);
      color: var(--danger-ink);
    }
    .session-chip.ended .dot { background: var(--danger); box-shadow: none; }

    .content { max-width: 540px; margin: 0 auto; padding: 0 16px; }

    .intro { padding: 26px 2px 18px; }
    .eyebrow {
      display: block;
      color: var(--primary);
      font-size: 11px;
      font-weight: 800;
      letter-spacing: .08em;
      text-transform: uppercase;
    }
    h1 {
      margin: 8px 0;
      font-size: 28px;
      line-height: 1.15;
      letter-spacing: -.8px;
      font-weight: 800;
    }
    .intro p {
      max-width: 42ch;
      margin: 0;
      color: var(--ink-2);
      font-size: 15px;
      line-height: 1.5;
    }

    .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 18px;
      box-shadow: var(--shadow-card);
    }
    .picker-card { padding: 16px; }
    .card-heading { margin: 0 2px 12px; }
    .card-heading h2 { margin: 0; font-size: 15px; line-height: 1.3; letter-spacing: -.1px; }
    .card-heading p { margin: 3px 0 0; color: var(--ink-3); font-size: 12.5px; line-height: 1.4; }

    .picker-actions { display: grid; gap: 10px; }
    .picker-action {
      width: 100%;
      min-height: 66px;
      display: flex;
      align-items: center;
      gap: 12px;
      padding: 12px 14px;
      border-radius: 14px;
      border: 1px solid transparent;
      text-align: left;
      cursor: pointer;
      transition: background-color .15s ease, border-color .15s ease, transform .1s ease, box-shadow .15s ease;
    }
    .picker-action:active:not(:disabled) { transform: scale(.992); }
    .picker-action:disabled { opacity: .52; cursor: default; }
    .picker-action-primary {
      background: var(--primary);
      color: #FFFFFF;
      box-shadow: 0 5px 14px rgba(29, 78, 216, .2);
    }
    .picker-action-primary:hover:not(:disabled) { background: var(--primary-hover); }
    .picker-action-secondary {
      background: var(--surface-muted);
      border-color: var(--border-strong);
      color: var(--ink);
    }
    .picker-action-secondary:hover:not(:disabled) {
      background: var(--primary-soft);
      border-color: var(--primary-border);
    }
    .action-icon {
      width: 40px;
      height: 40px;
      flex: 0 0 auto;
      display: grid;
      place-items: center;
      border-radius: 11px;
    }
    .action-icon svg { width: 22px; height: 22px; }
    .picker-action-primary .action-icon { background: rgba(255, 255, 255, .16); }
    .picker-action-secondary .action-icon {
      background: var(--primary-soft);
      border: 1px solid var(--primary-border);
      color: var(--primary);
    }
    .action-copy { min-width: 0; flex: 1; display: flex; flex-direction: column; gap: 2px; }
    .action-copy strong { font-size: 15px; font-weight: 700; line-height: 1.25; }
    .action-copy small { font-size: 12px; line-height: 1.3; }
    .picker-action-primary .action-copy small { color: rgba(255, 255, 255, .82); }
    .picker-action-secondary .action-copy small { color: var(--ink-3); }
    .action-chevron { width: 18px; height: 18px; flex: 0 0 auto; opacity: .78; }
    .picker-action-secondary .action-chevron { color: var(--ink-3); opacity: 1; }

    .formats {
      margin: 12px 0 0;
      text-align: center;
      color: var(--ink-3);
      font-size: 12px;
      font-weight: 500;
      line-height: 1.4;
    }
    .formats span { margin: 0 3px; color: var(--ink-subtle); }

    .visually-hidden {
      position: fixed;
      width: 1px;
      height: 1px;
      padding: 0;
      margin: -1px;
      overflow: hidden;
      clip: rect(0, 0, 0, 0);
      white-space: nowrap;
      border: 0;
      opacity: 0;
    }

    .alert {
      display: flex;
      align-items: flex-start;
      gap: 10px;
      margin-top: 14px;
      padding: 12px 14px;
      border: 1px solid var(--border);
      border-radius: 13px;
      font-size: 13.5px;
      line-height: 1.45;
      font-weight: 500;
    }
    .alert-error {
      background: var(--danger-soft);
      border-color: var(--danger-border);
      color: var(--danger-ink);
    }
    .alert-warning {
      background: var(--warning-soft);
      border-color: var(--warning-border);
      color: var(--warning-ink);
    }
    .alert-success {
      background: var(--success-soft);
      border-color: var(--success-border);
      color: var(--success-ink);
    }
    .alert-icon { width: 18px; height: 18px; flex: 0 0 auto; margin-top: 1px; }
    .alert-icon svg { width: 18px; height: 18px; }

    .queue-section { margin-top: 20px; }
    .section-head {
      display: flex;
      align-items: flex-end;
      justify-content: space-between;
      gap: 12px;
      margin: 0 2px 10px;
    }
    .section-head h2 { margin: 0; font-size: 15px; line-height: 1.3; letter-spacing: -.1px; }
    .section-head p { margin: 3px 0 0; color: var(--ink-3); font-size: 12px; line-height: 1.35; }
    .text-button {
      flex: 0 0 auto;
      min-height: 40px;
      padding: 8px 4px;
      border: 0;
      border-radius: 8px;
      background: transparent;
      color: var(--primary);
      font-size: 12.5px;
      font-weight: 700;
      cursor: pointer;
    }
    .text-button:hover:not(:disabled) { color: var(--primary-hover); text-decoration: underline; }
    .text-button:disabled { opacity: .45; cursor: default; }

    .queue { list-style: none; margin: 0; padding: 0; display: grid; gap: 10px; }
    .queue-item {
      display: flex;
      gap: 12px;
      padding: 12px;
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 16px;
      box-shadow: 0 1px 2px rgba(15, 23, 42, .03);
      transition: border-color .15s ease, background-color .15s ease;
    }
    .queue-item.status-done { border-color: var(--success-border); }
    .queue-item.status-error {
      border-color: var(--danger-border);
      background: #FFFCFD;
    }
    .thumb, .thumb-placeholder {
      width: 64px;
      height: 64px;
      flex: 0 0 auto;
      border-radius: 11px;
      border: 1px solid var(--border);
    }
    .thumb { display: block; object-fit: cover; background: var(--canvas-subtle); }
    .thumb-placeholder {
      display: grid;
      place-items: center;
      background: var(--surface-muted);
      color: var(--ink-subtle);
    }
    .thumb-placeholder svg { width: 24px; height: 24px; }

    .item-body { min-width: 0; flex: 1; display: flex; flex-direction: column; justify-content: center; gap: 3px; }
    .item-top { display: flex; align-items: flex-start; gap: 8px; }
    .item-name {
      min-width: 0;
      flex: 1;
      padding-top: 6px;
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
      font-size: 13.5px;
      font-weight: 650;
      color: var(--ink);
    }
    .remove-btn {
      width: 42px;
      height: 42px;
      margin: -7px -9px -7px 0;
      flex: 0 0 auto;
      display: grid;
      place-items: center;
      border: 0;
      border-radius: 10px;
      background: transparent;
      color: var(--ink-3);
      cursor: pointer;
    }
    .remove-btn svg { width: 18px; height: 18px; }
    .remove-btn:hover:not(:disabled) { background: var(--danger-soft); color: var(--danger); }
    .remove-btn:disabled { opacity: .35; cursor: default; }
    .item-meta { color: var(--ink-3); font-size: 11.5px; line-height: 1.35; }
    .item-status {
      display: flex;
      align-items: flex-start;
      gap: 5px;
      color: var(--ink-3);
      font-size: 11.5px;
      font-weight: 650;
      line-height: 1.4;
    }
    .status-icon {
      width: 14px;
      height: 14px;
      flex: 0 0 auto;
      display: grid;
      place-items: center;
      margin-top: 1px;
    }
    .status-icon svg { width: 14px; height: 14px; }
    .status-uploading .item-status { color: var(--primary-ink); }
    .status-done .item-status { color: var(--success-ink); }
    .status-error .item-status { color: var(--danger-ink); }
    .status-text { min-width: 0; overflow-wrap: anywhere; }
    .mini-spinner {
      width: 12px;
      height: 12px;
      border: 2px solid currentColor;
      border-right-color: transparent;
      border-radius: 50%;
      animation: spin .8s linear infinite;
    }
    .item-progress {
      display: none;
      height: 4px;
      margin-top: 4px;
      overflow: hidden;
      border-radius: 999px;
      background: var(--primary-soft);
    }
    .status-uploading .item-progress { display: block; }
    .item-progress-fill {
      display: block;
      width: 0;
      height: 100%;
      border-radius: inherit;
      background: var(--primary);
      transition: width .12s linear;
    }

    .help-card {
      display: flex;
      gap: 11px;
      margin-top: 18px;
      padding: 14px;
      border: 1px solid var(--border);
      border-radius: 14px;
      background: rgba(255, 255, 255, .65);
    }
    .help-icon {
      width: 32px;
      height: 32px;
      flex: 0 0 auto;
      display: grid;
      place-items: center;
      border-radius: 9px;
      border: 1px solid var(--primary-border);
      background: var(--primary-soft);
      color: var(--primary);
    }
    .help-icon svg { width: 18px; height: 18px; }
    .help-card strong { display: block; margin: 1px 0 2px; font-size: 12.5px; color: var(--ink); }
    .help-card p { margin: 0; color: var(--ink-3); font-size: 12px; line-height: 1.45; }

    .upload-bar {
      position: fixed;
      left: 0;
      right: 0;
      bottom: 0;
      z-index: 20;
      padding: 10px 16px calc(12px + env(safe-area-inset-bottom));
      border-top: 1px solid var(--border);
      background: rgba(255, 255, 255, .94);
      -webkit-backdrop-filter: blur(12px);
      backdrop-filter: blur(12px);
    }
    .upload-bar-inner { max-width: 508px; margin: 0 auto; }
    .upload-progress {
      max-width: 508px;
      height: 3px;
      margin: 0 auto 10px;
      overflow: hidden;
      border-radius: 999px;
      background: var(--primary-soft);
      opacity: 0;
      transition: opacity .15s ease;
    }
    .upload-progress.visible { opacity: 1; }
    .upload-progress-fill {
      display: block;
      width: 0;
      height: 100%;
      border-radius: inherit;
      background: var(--primary);
      transition: width .12s linear;
    }
    .upload-button {
      width: 100%;
      min-height: 52px;
      display: flex;
      align-items: center;
      justify-content: center;
      gap: 10px;
      padding: 12px 18px;
      border: 0;
      border-radius: 13px;
      background: var(--primary);
      color: #FFFFFF;
      font-size: 15px;
      font-weight: 700;
      cursor: pointer;
      box-shadow: 0 4px 12px rgba(29, 78, 216, .22);
      transition: background-color .15s ease, box-shadow .15s ease;
    }
    .upload-button:hover:not(:disabled) { background: var(--primary-hover); }
    .upload-button:disabled {
      background: var(--border);
      color: var(--ink-3);
      box-shadow: none;
      cursor: default;
    }
    .upload-button.is-uploading:disabled {
      background: var(--primary);
      color: #FFFFFF;
      opacity: .92;
    }
    .btn-spinner {
      width: 18px;
      height: 18px;
      flex: 0 0 auto;
      border: 2.5px solid rgba(255, 255, 255, .35);
      border-top-color: #FFFFFF;
      border-radius: 50%;
      animation: spin .8s linear infinite;
    }

    @keyframes spin { to { transform: rotate(360deg); } }

    @media (min-width: 600px) {
      .topbar { padding: 28px 20px 0; }
      .content { padding: 0 20px; }
      .intro { padding-top: 36px; }
      h1 { font-size: 31px; }
      .picker-card { padding: 20px; }
    }

    @media (prefers-reduced-motion: reduce) {
      *, *::before, *::after {
        animation-duration: .01ms !important;
        animation-iteration-count: 1 !important;
        transition-duration: .01ms !important;
        scroll-behavior: auto !important;
      }
    }
  </style>
</head>
<body>
  <div class="page" id="page">
    <header class="topbar">
      <div class="brand">
        <span class="brand-mark" aria-hidden="true">T</span>
        <span class="brand-name">TickX</span>
      </div>
      <div class="session-chip" id="sessionChip">
        <span class="dot" aria-hidden="true"></span>
        <span id="sessionText">Sesión activa</span>
      </div>
    </header>

    <main class="content">
      <section class="intro">
        <span class="eyebrow">Evidencia fotográfica</span>
        <h1>Agrega fotos al ticket</h1>
        <p>Envía fotos del equipo directo a la PC donde lo estás registrando.</p>
      </section>

      <section class="card picker-card" aria-labelledby="pickerTitle">
        <div class="card-heading">
          <h2 id="pickerTitle">Agrega una o varias fotos</h2>
          <p>Elige las que ya tienes o toma nuevas.</p>
        </div>
        <div class="picker-actions">
          <button type="button" id="galleryBtn" class="picker-action picker-action-primary">
            <span class="action-icon" aria-hidden="true" id="galleryIcon"></span>
            <span class="action-copy">
              <strong>Elegir de la galería</strong>
              <small>Selecciona varias fotos</small>
            </span>
            <span class="action-chevron" aria-hidden="true" id="galleryChevron"></span>
          </button>
          <button type="button" id="cameraBtn" class="picker-action picker-action-secondary">
            <span class="action-icon" aria-hidden="true" id="cameraIcon"></span>
            <span class="action-copy">
              <strong>Tomar foto</strong>
              <small>Usar la cámara ahora</small>
            </span>
            <span class="action-chevron" aria-hidden="true" id="cameraChevron"></span>
          </button>
        </div>
        <p class="formats">JPG, PNG o WebP <span aria-hidden="true">·</span> Máximo 15 MB por foto</p>
        <input id="galleryInput" class="visually-hidden" type="file" accept="image/*" multiple tabindex="-1" aria-hidden="true" />
        <input id="cameraInput" class="visually-hidden" type="file" accept="image/*" capture="environment" tabindex="-1" aria-hidden="true" />
      </section>

      <div id="alert" class="alert" role="alert" hidden>
        <span class="alert-icon" id="alertIcon" aria-hidden="true"></span>
        <span id="alertText"></span>
      </div>

      <section id="queueSection" class="queue-section" aria-labelledby="queueTitle" hidden>
        <div class="section-head">
          <div>
            <h2 id="queueTitle">Fotos seleccionadas</h2>
            <p id="queueCount"></p>
          </div>
          <button type="button" id="clearBtn" class="text-button">Vaciar lista</button>
        </div>
        <ul id="queue" class="queue"></ul>
      </section>

      <section class="help-card">
        <span class="help-icon" aria-hidden="true" id="wifiIcon"></span>
        <div>
          <strong>Conexión local</strong>
          <p>Tu celular y la PC deben estar en la misma red Wi-Fi. Las fotos no salen de tu red.</p>
        </div>
      </section>
    </main>

    <div id="uploadBar" class="upload-bar" hidden>
      <div id="uploadProgress" class="upload-progress" aria-hidden="true">
        <span id="uploadProgressFill" class="upload-progress-fill"></span>
      </div>
      <div class="upload-bar-inner">
        <button type="button" id="uploadBtn" class="upload-button">
          <span id="uploadSpinner" class="btn-spinner" aria-hidden="true" hidden></span>
          <span id="uploadBtnText">Subir fotos</span>
        </button>
      </div>
    </div>
  </div>

  <script>
    const token = '__TOKEN__';
    const MAX_FILE_BYTES = 15 * 1024 * 1024;
    const MAX_IMAGE_DIMENSION = 2560;
    const UPLOAD_TIMEOUT_MS = 120000;
    const ALLOWED_EXTENSIONS = new Set(['jpg', 'jpeg', 'png', 'webp']);
    const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/jpg', 'image/png', 'image/webp']);

    const ICONS = {
      image: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="3"/><circle cx="8.5" cy="9.5" r="1.5"/><path d="m21 15-4.5-4.5L7 20"/></svg>',
      camera: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 7h2.2l1.2-2h9.2l1.2 2H20a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1Z"/><circle cx="12" cy="13" r="3.5"/></svg>',
      chevron: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg>',
      close: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6 6 18"/></svg>',
      check: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m5 12.5 4.5 4.5L19 7.5"/></svg>',
      clock: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 1.8"/></svg>',
      alert: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 4 3.5 19h17L12 4Z"/><path d="M12 9v4.5"/><circle cx="12" cy="16.5" r=".7" fill="currentColor" stroke="none"/></svg>',
      wifi: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3.5 9.5a13 13 0 0 1 17 0"/><path d="M6.5 13a8.5 8.5 0 0 1 11 0"/><path d="M9.5 16.5a4 4 0 0 1 5 0"/><circle cx="12" cy="19.5" r=".8" fill="currentColor" stroke="none"/></svg>'
    };

    const pageEl = document.getElementById('page');
    const sessionChip = document.getElementById('sessionChip');
    const sessionText = document.getElementById('sessionText');
    const galleryInput = document.getElementById('galleryInput');
    const cameraInput = document.getElementById('cameraInput');
    const galleryBtn = document.getElementById('galleryBtn');
    const cameraBtn = document.getElementById('cameraBtn');
    const alertBox = document.getElementById('alert');
    const alertIcon = document.getElementById('alertIcon');
    const alertText = document.getElementById('alertText');
    const queueSection = document.getElementById('queueSection');
    const queueEl = document.getElementById('queue');
    const queueCount = document.getElementById('queueCount');
    const clearBtn = document.getElementById('clearBtn');
    const uploadBar = document.getElementById('uploadBar');
    const uploadBtn = document.getElementById('uploadBtn');
    const uploadBtnText = document.getElementById('uploadBtnText');
    const uploadSpinner = document.getElementById('uploadSpinner');
    const uploadProgressTrack = document.getElementById('uploadProgress');
    const uploadProgressFill = document.getElementById('uploadProgressFill');

    let items = [];
    let nextItemId = 1;
    let preparingCount = 0;
    let uploading = false;
    let sessionEnded = false;
    let uploadLabel = '';
    let uploadProgress = 0;

    document.getElementById('galleryIcon').innerHTML = ICONS.image;
    document.getElementById('galleryChevron').innerHTML = ICONS.chevron;
    document.getElementById('cameraIcon').innerHTML = ICONS.camera;
    document.getElementById('cameraChevron').innerHTML = ICONS.chevron;
    document.getElementById('wifiIcon').innerHTML = ICONS.wifi;

    class UploadError extends Error {
      constructor(userMessage, options) {
        super(userMessage);
        this.userMessage = userMessage;
        const opts = options || {};
        this.retryable = opts.retryable === true;
        this.sessionEnded = opts.sessionEnded === true;
      }
    }

    function userError(message) {
      const error = new Error(message);
      error.userMessage = message;
      return error;
    }

    function extensionOf(name) {
      const value = String(name || '');
      const lastDot = value.lastIndexOf('.');
      return lastDot > 0 ? value.slice(lastDot + 1).toLowerCase() : '';
    }

    function baseNameOf(name) {
      const value = String(name || 'foto');
      const lastDot = value.lastIndexOf('.');
      const base = lastDot > 0 ? value.slice(0, lastDot) : value;
      return base || 'foto';
    }

    function hasAllowedFormat(file) {
      const mime = String(file.type || '').toLowerCase();
      return ALLOWED_EXTENSIONS.has(extensionOf(file.name || '')) &&
        (mime === '' || ALLOWED_MIME_TYPES.has(mime));
    }

    function isDirectlySupported(file) {
      return hasAllowedFormat(file) && file.size > 0 && file.size <= MAX_FILE_BYTES;
    }

    function loadImage(blob) {
      return new Promise((resolve, reject) => {
        const url = URL.createObjectURL(blob);
        const image = new Image();
        image.decoding = 'async';
        image.onload = () => {
          URL.revokeObjectURL(url);
          resolve(image);
        };
        image.onerror = () => {
          URL.revokeObjectURL(url);
          reject(new Error('image_decode_failed'));
        };
        image.src = url;
      });
    }

    function canvasToBlob(canvas, type, quality) {
      return new Promise((resolve) => canvas.toBlob(resolve, type, quality));
    }

    async function convertToJpeg(image, file, width, height) {
      const canvas = document.createElement('canvas');
      const context = canvas.getContext('2d');
      if (!context || typeof canvas.toBlob !== 'function') {
        throw userError('Este navegador no pudo preparar la imagen. Intenta con otra foto.');
      }
      let scale = Math.min(1, MAX_IMAGE_DIMENSION / Math.max(width, height));
      let quality = 0.9;
      let blob = null;
      for (let attempt = 0; attempt < 7; attempt += 1) {
        const targetWidth = Math.max(1, Math.round(width * scale));
        const targetHeight = Math.max(1, Math.round(height * scale));
        canvas.width = targetWidth;
        canvas.height = targetHeight;
        context.fillStyle = '#ffffff';
        context.fillRect(0, 0, targetWidth, targetHeight);
        context.imageSmoothingEnabled = true;
        context.imageSmoothingQuality = 'high';
        context.drawImage(image, 0, 0, targetWidth, targetHeight);
        blob = await canvasToBlob(canvas, 'image/jpeg', quality);
        if (!blob) {
          throw userError('No se pudo convertir la imagen a JPG.');
        }
        if (blob.size <= MAX_FILE_BYTES) {
          break;
        }
        if (scale > 0.35) {
          scale *= 0.8;
        } else {
          quality = Math.max(0.55, quality - 0.08);
        }
      }
      if (!blob || blob.size > MAX_FILE_BYTES) {
        throw userError('La foto sigue siendo demasiado pesada. Intenta con otra imagen.');
      }
      const output = new File([blob], baseNameOf(file.name) + '.jpg', {
        type: 'image/jpeg',
        lastModified: Date.now()
      });
      const note = hasAllowedFormat(file) && file.size > MAX_FILE_BYTES
        ? 'Reducida para enviar'
        : 'Convertida a JPG';
      return { file: output, note: note };
    }

    async function prepareImage(file) {
      if (!file || file.size <= 0) {
        throw userError('La imagen está vacía o no se pudo leer.');
      }
      let image;
      try {
        image = await loadImage(file);
      } catch (_) {
        throw userError('No se pudo leer esta imagen. Usa una foto JPG, PNG o WebP.');
      }
      const width = image.naturalWidth || image.width;
      const height = image.naturalHeight || image.height;
      if (!width || !height) {
        throw userError('No se pudo leer esta imagen. Usa una foto JPG, PNG o WebP.');
      }
      if (isDirectlySupported(file)) {
        return { file: file, note: '' };
      }
      return convertToJpeg(image, file, width, height);
    }

    function formatBytes(bytes) {
      const value = Number(bytes) || 0;
      if (value >= 1024 * 1024) {
        return (value / (1024 * 1024)).toFixed(1) + ' MB';
      }
      if (value >= 1024) {
        return Math.round(value / 1024) + ' KB';
      }
      return value + ' B';
    }

    function showAlert(kind, message) {
      alertBox.hidden = false;
      alertBox.className = 'alert alert-' + kind;
      alertIcon.innerHTML = kind === 'success' ? ICONS.check : ICONS.alert;
      alertText.textContent = message;
    }

    function hideAlert() {
      alertBox.hidden = true;
      alertText.textContent = '';
    }

    function syncUploadProgressDom() {
      uploadProgressTrack.classList.add('visible');
      uploadProgressFill.style.width = Math.round(uploadProgress * 100) + '%';
      if (uploading) {
        uploadBtnText.textContent = uploadLabel || 'Subiendo fotos…';
      }
    }

    function setItemStatusContent(item, iconEl, textEl) {
      iconEl.replaceChildren();
      if (item.status === 'preparing') {
        const spinner = document.createElement('span');
        spinner.className = 'mini-spinner';
        iconEl.appendChild(spinner);
        textEl.textContent = 'Preparando imagen…';
      } else if (item.status === 'pending') {
        iconEl.innerHTML = ICONS.clock;
        textEl.textContent = 'Lista para enviar';
      } else if (item.status === 'uploading') {
        const spinner = document.createElement('span');
        spinner.className = 'mini-spinner';
        iconEl.appendChild(spinner);
        textEl.textContent = 'Subiendo… ' + Math.round((item.progress || 0) * 100) + '%';
      } else if (item.status === 'done') {
        iconEl.innerHTML = ICONS.check;
        textEl.textContent = 'Agregada al ticket en la PC';
      } else {
        iconEl.innerHTML = ICONS.alert;
        textEl.textContent = item.error || 'No se pudo enviar la foto.';
      }
    }

    function createQueueItem(item) {
      const row = document.createElement('li');
      row.className = 'queue-item status-' + item.status;
      row.dataset.id = String(item.id);

      const thumbWrap = document.createElement('div');
      if (item.previewUrl) {
        const image = document.createElement('img');
        image.className = 'thumb';
        image.src = item.previewUrl;
        image.alt = '';
        image.draggable = false;
        thumbWrap.appendChild(image);
      } else {
        const placeholder = document.createElement('div');
        placeholder.className = 'thumb-placeholder';
        placeholder.innerHTML = ICONS.image;
        thumbWrap.appendChild(placeholder);
      }
      row.appendChild(thumbWrap);

      const body = document.createElement('div');
      body.className = 'item-body';

      const top = document.createElement('div');
      top.className = 'item-top';
      const name = document.createElement('span');
      name.className = 'item-name';
      name.textContent = item.originalName;
      name.title = item.originalName;
      const remove = document.createElement('button');
      remove.type = 'button';
      remove.className = 'remove-btn';
      remove.disabled = uploading || preparingCount > 0;
      remove.setAttribute('aria-label', 'Quitar ' + item.originalName);
      remove.innerHTML = ICONS.close;
      remove.addEventListener('click', () => removeItem(item.id));
      top.append(name, remove);
      body.appendChild(top);

      const meta = document.createElement('div');
      meta.className = 'item-meta';
      let metaText = formatBytes(item.originalSize);
      if (item.note) {
        metaText += ' · ' + item.note;
      }
      meta.textContent = metaText;
      body.appendChild(meta);

      const status = document.createElement('div');
      status.className = 'item-status';
      const statusIcon = document.createElement('span');
      statusIcon.className = 'status-icon';
      const statusText = document.createElement('span');
      statusText.className = 'status-text';
      setItemStatusContent(item, statusIcon, statusText);
      status.append(statusIcon, statusText);
      body.appendChild(status);

      const progress = document.createElement('div');
      progress.className = 'item-progress';
      const fill = document.createElement('span');
      fill.className = 'item-progress-fill';
      fill.style.width = Math.round((item.progress || 0) * 100) + '%';
      progress.appendChild(fill);
      body.appendChild(progress);

      row.appendChild(body);
      return row;
    }

    function queueSummary(total, done) {
      const base = total + (total === 1 ? ' foto' : ' fotos');
      if (done > 0) {
        return base + ' en la lista · ' + done + (done === 1 ? ' enviada' : ' enviadas');
      }
      return base + ' en la lista';
    }

    function render() {
      const hasItems = items.length > 0;
      queueSection.hidden = !hasItems;
      queueEl.replaceChildren();

      let actionable = 0;
      let retryableErrors = 0;
      let pending = 0;
      let preparing = 0;
      let doneCount = 0;

      items.forEach((item) => {
        if (item.status === 'pending') {
          pending += 1;
          actionable += 1;
        } else if (item.status === 'error' && item.retryable) {
          retryableErrors += 1;
          actionable += 1;
        } else if (item.status === 'done') {
          doneCount += 1;
        } else if (item.status === 'preparing') {
          preparing += 1;
        }
        queueEl.appendChild(createQueueItem(item));
      });

      const preparingNow = preparingCount > 0 || preparing > 0;
      queueCount.textContent = queueSummary(items.length, doneCount);

      const interactionLocked = uploading || preparingNow;
      clearBtn.disabled = interactionLocked;
      galleryBtn.disabled = interactionLocked || sessionEnded;
      cameraBtn.disabled = interactionLocked || sessionEnded;

      const showBar = !sessionEnded && (uploading || preparingNow || actionable > 0);
      uploadBar.hidden = !showBar;
      pageEl.classList.toggle('has-upload-bar', showBar);
      uploadBtn.disabled = uploading || preparingNow || sessionEnded || actionable === 0;
      uploadBtn.classList.toggle('is-uploading', uploading);
      uploadSpinner.hidden = !uploading;

      if (uploading) {
        uploadBtnText.textContent = uploadLabel || 'Subiendo fotos…';
        uploadProgressTrack.classList.add('visible');
        uploadProgressFill.style.width = Math.round(uploadProgress * 100) + '%';
      } else if (preparingNow) {
        uploadBtnText.textContent = 'Preparando fotos…';
        uploadProgressTrack.classList.remove('visible');
        uploadProgressFill.style.width = '0%';
      } else if (retryableErrors > 0 && pending === 0) {
        uploadBtnText.textContent = 'Reintentar ' + retryableErrors + (retryableErrors === 1 ? ' foto' : ' fotos');
        uploadProgressTrack.classList.remove('visible');
        uploadProgressFill.style.width = '0%';
      } else {
        const count = actionable;
        uploadBtnText.textContent = 'Subir ' + count + (count === 1 ? ' foto' : ' fotos');
        uploadProgressTrack.classList.remove('visible');
        uploadProgressFill.style.width = '0%';
      }
    }

    function updateItemProgress(item) {
      const row = queueEl.querySelector('.queue-item[data-id="' + item.id + '"]');
      if (!row) {
        return;
      }
      const text = row.querySelector('.status-text');
      const fill = row.querySelector('.item-progress-fill');
      const percentage = Math.round(item.progress * 100);
      if (text) {
        text.textContent = 'Subiendo… ' + percentage + '%';
      }
      if (fill) {
        fill.style.width = percentage + '%';
      }
    }

    function revokePreview(item) {
      if (item.previewUrl) {
        URL.revokeObjectURL(item.previewUrl);
        item.previewUrl = null;
      }
    }

    function removeItem(id) {
      if (uploading || preparingCount > 0) {
        return;
      }
      const index = items.findIndex((item) => item.id === id);
      if (index < 0) {
        return;
      }
      revokePreview(items[index]);
      items.splice(index, 1);
      hideAlert();
      render();
    }

    function clearAll() {
      if (uploading || preparingCount > 0) {
        return;
      }
      items.forEach(revokePreview);
      items = [];
      hideAlert();
      render();
    }

    async function addFiles(fileList) {
      const files = Array.from(fileList || []);
      if (!files.length || uploading || preparingCount > 0 || sessionEnded) {
        return;
      }
      hideAlert();
      const newEntries = files.map((file) => {
        const item = {
          id: nextItemId++,
          originalName: file.name || 'Foto',
          originalSize: file.size || 0,
          file: null,
          previewUrl: null,
          note: '',
          status: 'preparing',
          progress: 0,
          error: null,
          retryable: false
        };
        items.push(item);
        preparingCount += 1;
        return { file: file, item: item };
      });
      render();

      for (const entry of newEntries) {
        const file = entry.file;
        const item = entry.item;
        try {
          const prepared = await prepareImage(file);
          if (!items.includes(item)) {
            continue;
          }
          item.file = prepared.file;
          item.note = prepared.note;
          item.previewUrl = URL.createObjectURL(prepared.file);
          item.status = 'pending';
        } catch (error) {
          if (!items.includes(item)) {
            continue;
          }
          item.status = 'error';
          item.retryable = false;
          item.error = error && error.userMessage
            ? error.userMessage
            : 'No se pudo leer esta imagen. Usa JPG, PNG o WebP.';
        } finally {
          preparingCount = Math.max(0, preparingCount - 1);
          render();
        }
      }
    }

    function mapUploadError(status, data) {
      const serverMessage = data && typeof data.error === 'string' && data.error.trim()
        ? data.error.trim()
        : '';
      if (status === 403 || status === 503) {
        return new UploadError('La sesión terminó. Vuelve a abrir el enlace o el QR desde la PC.', {
          sessionEnded: true
        });
      }
      if (status === 413) {
        return new UploadError(serverMessage || 'La foto supera el límite de 15 MB.', {});
      }
      if (status === 415) {
        return new UploadError(serverMessage || 'Formato no compatible. Usa JPG, PNG o WebP.', {});
      }
      if (status === 400) {
        return new UploadError(serverMessage || 'La foto no es válida.', {});
      }
      if (status >= 500) {
        return new UploadError(serverMessage || 'La PC tuvo un problema al recibir la foto. Intenta de nuevo.', {
          retryable: true
        });
      }
      return new UploadError(serverMessage || 'No se pudo enviar la foto. Intenta de nuevo.', {
        retryable: true
      });
    }

    function uploadOne(item, onProgress) {
      return new Promise((resolve, reject) => {
        const xhr = new XMLHttpRequest();
        xhr.open('POST', '/upload?token=' + encodeURIComponent(token), true);
        xhr.timeout = UPLOAD_TIMEOUT_MS;
        xhr.upload.onprogress = (event) => {
          if (event.lengthComputable && event.total > 0) {
            onProgress(event.loaded / event.total);
          }
        };
        xhr.onload = () => {
          let data = null;
          try {
            data = JSON.parse(xhr.responseText);
          } catch (_) {
            data = null;
          }
          if (xhr.status >= 200 && xhr.status < 300 && data && data.ok === true) {
            onProgress(1);
            resolve(data);
            return;
          }
          reject(mapUploadError(xhr.status, data));
        };
        xhr.onerror = () => {
          reject(new UploadError(
            'No se pudo conectar con la PC. Verifica que siga encendida, con TickX abierto y en la misma red Wi-Fi.',
            { retryable: true }
          ));
        };
        xhr.ontimeout = () => {
          reject(new UploadError('La carga tardó demasiado. Intenta de nuevo.', { retryable: true }));
        };
        xhr.onabort = () => {
          reject(new UploadError('Se interrumpió el envío. Intenta de nuevo.', { retryable: true }));
        };
        const formData = new FormData();
        formData.append('files', item.file, item.file.name);
        xhr.send(formData);
      });
    }

    function markSessionEnded() {
      if (sessionEnded) {
        return;
      }
      sessionEnded = true;
      sessionChip.classList.add('ended');
      sessionText.textContent = 'Sesión terminada';
      render();
    }

    async function uploadAll() {
      if (uploading || preparingCount > 0 || sessionEnded) {
        return;
      }
      const targets = items.filter((item) => item.file &&
        (item.status === 'pending' || (item.status === 'error' && item.retryable)));
      if (!targets.length) {
        return;
      }

      hideAlert();
      uploading = true;
      targets.forEach((item) => {
        item.status = 'pending';
        item.error = null;
        item.retryable = false;
        item.progress = 0;
      });
      uploadProgress = 0;
      uploadLabel = 'Subiendo 1 de ' + targets.length + '…';
      render();

      let successCount = 0;
      let failedCount = 0;
      let stoppedBySession = false;

      for (let index = 0; index < targets.length; index += 1) {
        const item = targets[index];
        if (stoppedBySession) {
          item.status = 'error';
          item.error = 'La sesión terminó antes de enviar esta foto.';
          item.retryable = false;
          item.progress = 0;
          failedCount += 1;
          continue;
        }

        item.status = 'uploading';
        item.progress = 0;
        item.error = null;
        uploadLabel = 'Subiendo ' + (index + 1) + ' de ' + targets.length + '…';
        uploadProgress = index / targets.length;
        render();

        try {
          await uploadOne(item, (fraction) => {
            item.progress = Math.max(0, Math.min(1, fraction));
            uploadProgress = Math.min(1, (index + item.progress) / targets.length);
            syncUploadProgressDom();
            updateItemProgress(item);
          });
          item.status = 'done';
          item.progress = 1;
          successCount += 1;
        } catch (error) {
          item.status = 'error';
          item.progress = 0;
          item.retryable = !!(error && error.retryable === true);
          item.error = error && error.userMessage
            ? error.userMessage
            : 'No se pudo enviar la foto.';
          failedCount += 1;
          if (error && error.sessionEnded) {
            stoppedBySession = true;
            markSessionEnded();
          }
        }
        uploadProgress = (index + 1) / targets.length;
        render();
      }

      uploading = false;
      uploadLabel = '';
      uploadProgress = 0;
      render();

      const retryableFailures = targets.filter((item) =>
        item.status === 'error' && item.retryable).length;

      if (failedCount === 0) {
        showAlert(
          'success',
          successCount === 1
            ? 'Foto agregada al ticket en la PC.'
            : successCount + ' fotos agregadas al ticket en la PC.'
        );
      } else if (successCount > 0) {
        showAlert(
          'warning',
          'Se enviaron ' + successCount + ' de ' + targets.length + ' fotos. ' +
            (retryableFailures > 0
              ? 'Revisa las marcadas en rojo; puedes reintentar las pendientes.'
              : 'Revisa las marcadas en rojo.')
        );
      } else if (stoppedBySession) {
        showAlert('error', 'La sesión terminó. Vuelve a abrir el enlace o el QR desde la PC.');
      } else if (retryableFailures > 0) {
        showAlert('error', 'No se pudo enviar ninguna foto. Revisa los errores y vuelve a intentarlo.');
      } else {
        showAlert('error', 'No se pudo enviar ninguna foto. Revisa los errores de la lista.');
      }
    }

    galleryBtn.addEventListener('click', () => {
      if (!galleryBtn.disabled) {
        galleryInput.click();
      }
    });
    cameraBtn.addEventListener('click', () => {
      if (!cameraBtn.disabled) {
        cameraInput.click();
      }
    });
    galleryInput.addEventListener('change', () => {
      const selected = Array.from(galleryInput.files || []);
      galleryInput.value = '';
      addFiles(selected);
    });
    cameraInput.addEventListener('change', () => {
      const selected = Array.from(cameraInput.files || []);
      cameraInput.value = '';
      addFiles(selected);
    });
    uploadBtn.addEventListener('click', uploadAll);
    clearBtn.addEventListener('click', clearAll);

    window.addEventListener('beforeunload', (event) => {
      if (uploading) {
        event.preventDefault();
        event.returnValue = '';
      }
    });

    render();
  </script>
</body>
</html>
''';

const String _sessionEndedHtml = r'''
<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <meta name="theme-color" content="#F5F7FA" />
  <title>TickX · Sesión terminada</title>
  <link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 64 64'%3E%3Crect width='64' height='64' rx='16' fill='%231D4ED8'/%3E%3Cpath d='M17 19h30v9H37v22h-10V28H17z' fill='%23fff'/%3E%3C/svg%3E" />
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      min-height: 100vh;
      display: grid;
      place-items: center;
      padding: 24px 16px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif;
      color: #0F172A;
      background: #F5F7FA;
      -webkit-font-smoothing: antialiased;
    }
    .card {
      width: 100%;
      max-width: 430px;
      padding: 28px 24px;
      text-align: center;
      background: #FFFFFF;
      border: 1px solid #E2E8F0;
      border-radius: 20px;
      box-shadow: 0 2px 8px rgba(15, 23, 42, .04);
    }
    .mark {
      width: 44px;
      height: 44px;
      margin: 0 auto 16px;
      display: grid;
      place-items: center;
      border-radius: 13px;
      background: #1D4ED8;
      color: #FFFFFF;
      font-size: 21px;
      font-weight: 800;
      box-shadow: 0 4px 10px rgba(29, 78, 216, .22);
    }
    .icon {
      width: 58px;
      height: 58px;
      margin: 0 auto 18px;
      display: grid;
      place-items: center;
      border-radius: 16px;
      background: #FEF2F2;
      border: 1px solid #FECACA;
      color: #BE123C;
    }
    .icon svg { width: 28px; height: 28px; }
    h1 { margin: 0 0 8px; font-size: 23px; line-height: 1.25; letter-spacing: -.4px; }
    p { margin: 0; color: #475569; font-size: 14.5px; line-height: 1.55; }
    .hint {
      margin-top: 18px;
      padding: 13px 14px;
      border-radius: 12px;
      background: #F8FAFC;
      border: 1px solid #E2E8F0;
      color: #334155;
      font-size: 13px;
      line-height: 1.5;
      text-align: left;
    }
    .hint strong { color: #0F172A; }
  </style>
</head>
<body>
  <main class="card">
    <div class="mark" aria-hidden="true">T</div>
    <div class="icon" aria-hidden="true">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">
        <path d="M12 4 3.5 19h17L12 4Z"/>
        <path d="M12 9v4.5"/>
        <circle cx="12" cy="16.5" r=".7" fill="currentColor" stroke="none"/>
      </svg>
    </div>
    <h1>Esta sesión ya terminó</h1>
    <p>El enlace de carga dejó de funcionar porque se cerró el formulario en la PC o se inició una sesión nueva.</p>
    <div class="hint">
      <strong>¿Qué hago ahora?</strong><br />
      Abre de nuevo <strong>Nuevo Equipo</strong> o el formulario del ticket en la PC y escanea el nuevo código QR.
    </div>
  </main>
</body>
</html>
''';
