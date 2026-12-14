import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/services/ticket_pdf_service.dart';

import 'test_helpers.dart';

const String _onePixelPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDirectory;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('tickx_pdf_test_');
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('genera un PDF con acentos e imágenes adjuntas', () async {
    final image = File(p.join(tempDirectory.path, 'foto.png'));
    await image.writeAsBytes(base64Decode(_onePixelPngBase64));
    final ticket = sampleTicket(customerName: 'Ana Pérez').copyWith(
      customerReportedIssue: 'La pantalla parpadea y se apaga',
      imagePaths: [image.path, p.join(tempDirectory.path, 'no-existe.jpg')],
    );

    final bytes = await TicketPdfService.buildPdfBytes(ticket);

    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('omite una imagen dañada sin impedir la generación del PDF', () async {
    final broken = File(p.join(tempDirectory.path, 'rota.jpg'));
    await broken.writeAsString('esto no es una imagen');
    final ticket = sampleTicket().copyWith(imagePaths: [broken.path]);

    final bytes = await TicketPdfService.buildPdfBytes(ticket);

    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
