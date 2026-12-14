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
        await _respondText(
          request.response,
          HttpStatus.forbidden,
          'Enlace no válido o sesión finalizada.',
        );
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
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>TickX - Subir imágenes</title>
  <style>
    body { font-family: Arial, sans-serif; margin: 0; background: #f6f8fb; color: #1f2937; }
    .wrap { max-width: 520px; margin: 24px auto; padding: 16px; }
    .card { background: #fff; border-radius: 14px; padding: 18px; box-shadow: 0 2px 8px rgba(0,0,0,.08); }
    h1 { font-size: 20px; margin-top: 0; }
    p { color: #4b5563; }
    input, button { width: 100%; font-size: 16px; margin-top: 10px; box-sizing: border-box; }
    button { background: #2563eb; color: #fff; border: none; border-radius: 10px; padding: 12px; }
    button:disabled { opacity: .6; }
    .ok { margin-top: 12px; color: #166534; font-weight: 600; }
    .err { margin-top: 12px; color: #991b1b; font-weight: 600; }
    .hint { font-size: 13px; color: #6b7280; margin-top: 10px; }
  </style>
</head>
<body>
  <div class="wrap">
    <div class="card">
      <h1>Subir fotos a TickX</h1>
      <p>Toma fotos o elige imágenes para enviarlas al ticket que estás creando en la PC.</p>
      <input id="files" type="file" accept="image/jpeg,image/png,image/webp" capture="environment" multiple />
      <button id="send">Subir imágenes</button>
      <div id="msg"></div>
      <p class="hint">Máximo 8 imágenes por carga, 15 MB cada una. Formatos: JPG, PNG o WebP.</p>
    </div>
  </div>
  <script>
    const token = '__TOKEN__';
    const btn = document.getElementById('send');
    const fileInput = document.getElementById('files');
    const msg = document.getElementById('msg');

    btn.addEventListener('click', async () => {
      if (!fileInput.files || fileInput.files.length === 0) {
        msg.className = 'err';
        msg.textContent = 'Selecciona al menos una imagen.';
        return;
      }

      const fd = new FormData();
      for (const f of fileInput.files) {
        fd.append('files', f, f.name);
      }

      btn.disabled = true;
      btn.textContent = 'Subiendo...';
      msg.textContent = '';

      try {
        const res = await fetch('/upload?token=' + encodeURIComponent(token), {
          method: 'POST',
          body: fd,
        });
        const data = await res.json().catch(() => null);
        if (!res.ok) {
          throw new Error(data && data.error ? data.error : 'Error de carga');
        }
        msg.className = 'ok';
        msg.textContent = 'Imágenes subidas correctamente. Puedes volver a tomar más.';
        fileInput.value = '';
      } catch (e) {
        msg.className = 'err';
        msg.textContent = e && e.message
          ? e.message
          : 'No se pudo subir. Verifica que PC y celular estén en la misma red Wi-Fi.';
      } finally {
        btn.disabled = false;
        btn.textContent = 'Subir imágenes';
      }
    });
  </script>
</body>
</html>
''';
