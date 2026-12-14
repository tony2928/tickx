import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tickx/services/mobile_upload_server.dart';

import 'test_helpers.dart';

const List<int> _validPngHeader = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x00,
];

void main() {
  late TestStorage storage;
  late MobileUploadServer server;
  late String url;
  late Uri baseUri;
  late List<String> uploadedPaths;

  setUp(() async {
    storage = await TestStorage.create();
    uploadedPaths = [];
    server = MobileUploadServer();
    url = await server.start(
      bindAddress: InternetAddress.loopbackIPv4,
      advertisedAddress: InternetAddress.loopbackIPv4,
      onImageUploaded: uploadedPaths.add,
    );
    baseUri = Uri.parse(url);
  });

  tearDown(() async {
    await server.stop();
    await storage.dispose();
  });

  test(
    'el enlace incluye token y la página lo usa sin exponer marcador',
    () async {
      expect(
        baseUri.queryParameters['token'],
        matches(RegExp(r'^[0-9a-f]{32}$')),
      );

      final unauthorized = await _request(
        baseUri.replace(query: ''),
        method: 'GET',
      );
      expect(unauthorized.statusCode, HttpStatus.forbidden);

      final page = await _request(baseUri, method: 'GET');
      expect(page.statusCode, HttpStatus.ok);
      expect(page.body, contains(baseUri.queryParameters['token']!));
      expect(page.body, isNot(contains('__TOKEN__')));
    },
  );

  test(
    'acepta una imagen válida, notifica la ruta y limpia al detener',
    () async {
      final response = await _upload(
        baseUri,
        fileName: 'foto.png',
        bytes: _validPngHeader,
      );

      expect(response.statusCode, HttpStatus.ok);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      expect(data['ok'], isTrue);
      expect(data['count'], 1);
      expect(uploadedPaths, hasLength(1));
      final savedFile = File(uploadedPaths.single);
      expect(await savedFile.exists(), isTrue);
      expect(await savedFile.readAsBytes(), _validPngHeader);
      expect(savedFile.path, contains('upload_sessions'));

      final uploadDirectory = savedFile.parent;
      await server.stop();
      expect(await uploadDirectory.exists(), isFalse);
    },
  );

  test('rechaza archivos que no son imágenes permitidas', () async {
    final wrongExtension = await _upload(
      baseUri,
      fileName: 'nota.txt',
      bytes: utf8.encode('hola'),
    );
    expect(wrongExtension.statusCode, HttpStatus.unsupportedMediaType);

    final fakeImage = await _upload(
      baseUri,
      fileName: 'falsa.png',
      bytes: utf8.encode('esto no es un png'),
    );
    expect(fakeImage.statusCode, HttpStatus.unsupportedMediaType);

    expect(uploadedPaths, isEmpty);
  });

  test('rechaza imágenes que superan el tamaño máximo', () async {
    await server.stop();
    server = MobileUploadServer(maxFileBytes: 8);
    url = await server.start(
      bindAddress: InternetAddress.loopbackIPv4,
      advertisedAddress: InternetAddress.loopbackIPv4,
      onImageUploaded: uploadedPaths.add,
    );
    baseUri = Uri.parse(url);

    final tooLarge = await _upload(
      baseUri,
      fileName: 'grande.png',
      bytes: _validPngHeader,
    );

    expect(tooLarge.statusCode, HttpStatus.requestEntityTooLarge);
    expect(uploadedPaths, isEmpty);
  });
}

Future<_HttpResult> _upload(
  Uri baseUri, {
  required String fileName,
  required List<int> bytes,
}) async {
  const boundary = 'tickx-test-boundary';
  final header = latin1.encode(
    '--$boundary\r\n'
    'Content-Disposition: form-data; name="files"; filename="$fileName"\r\n'
    'Content-Type: image/png\r\n\r\n',
  );
  final footer = latin1.encode('\r\n--$boundary--\r\n');
  final body = <int>[...header, ...bytes, ...footer];

  final client = HttpClient();
  try {
    final request = await client.openUrl(
      'POST',
      baseUri.resolve(
        '/upload${baseUri.hasQuery ? '?token=${baseUri.queryParameters['token']}' : ''}',
      ),
    );
    request.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: {'boundary': boundary},
    );
    request.headers.contentLength = body.length;
    request.add(body);
    final response = await request.close();
    final responseBody = await utf8.decoder.bind(response).join();
    return _HttpResult(response.statusCode, responseBody);
  } finally {
    client.close(force: true);
  }
}

Future<_HttpResult> _request(Uri uri, {required String method}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    final response = await request.close();
    final body = await utf8.decoder.bind(response).join();
    return _HttpResult(response.statusCode, body);
  } finally {
    client.close(force: true);
  }
}

class _HttpResult {
  final int statusCode;
  final String body;

  const _HttpResult(this.statusCode, this.body);
}
