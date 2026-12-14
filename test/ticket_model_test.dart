import 'package:flutter_test/flutter_test.dart';
import 'package:tickx/models/ticket.dart';

void main() {
  group('RepairTicket', () {
    test('convierte a mapa y recupera todos los campos', () {
      final original = RepairTicket(
        id: 'TX-20261214-103000-123',
        customerName: 'Ana Pérez',
        receivedBy: 'Luis',
        phoneNumber: '555-123-4567',
        deviceType: DeviceType.desktop,
        deviceModel: 'PC de escritorio',
        customerReportedIssue: 'Se apaga sola',
        physicalCondition: 'Gabinete con rayones',
        technicianAssessment: 'Fuente de poder dañada',
        imagePaths: const ['C:/datos/foto1.jpg', 'C:/datos/foto2.png'],
        dateReceived: DateTime(2026, 12, 14, 10, 30),
        status: RepairStatus.waitingForParts,
        isArchived: true,
      );

      final restored = RepairTicket.fromMap(original.toMap());

      expect(restored.id, original.id);
      expect(restored.customerName, original.customerName);
      expect(restored.receivedBy, original.receivedBy);
      expect(restored.phoneNumber, original.phoneNumber);
      expect(restored.deviceType, original.deviceType);
      expect(restored.deviceModel, original.deviceModel);
      expect(restored.customerReportedIssue, original.customerReportedIssue);
      expect(restored.physicalCondition, original.physicalCondition);
      expect(restored.technicianAssessment, original.technicianAssessment);
      expect(restored.imagePaths, original.imagePaths);
      expect(restored.dateReceived, original.dateReceived);
      expect(restored.status, original.status);
      expect(restored.isArchived, isTrue);
    });

    test('tolera campos faltantes o valores desconocidos', () {
      final restored = RepairTicket.fromMap({
        'id': 'TX-1',
        'deviceType': 'desconocido',
        'status': 'desconocido',
        'imagePaths': 'no-es-lista',
      });

      expect(restored.id, 'TX-1');
      expect(restored.customerName, '');
      expect(restored.deviceType, DeviceType.other);
      expect(restored.status, RepairStatus.received);
      expect(restored.imagePaths, isEmpty);
      expect(restored.isArchived, isFalse);
    });

    test(
      'copyWith no comparte la lista de imágenes ni modifica el original',
      () {
        final original = sampleTicketForModel();
        final copy = original.copyWith(
          status: RepairStatus.ready,
          imagePaths: ['C:/datos/nueva.jpg'],
        );

        copy.imagePaths.add('C:/datos/otra.jpg');

        expect(original.status, RepairStatus.received);
        expect(original.imagePaths, ['C:/datos/vieja.jpg']);
        expect(copy.status, RepairStatus.ready);
      },
    );

    test('generateId incluye fecha legible y sufijo aleatorio', () {
      final id = RepairTicket.generateId(DateTime(2026, 1, 2, 3, 4, 5));
      expect(id, matches(RegExp(r'^TX-20260102-030405-\d{3}$')));
    });
  });
}

RepairTicket sampleTicketForModel() {
  return RepairTicket(
    id: 'TX-1',
    customerName: 'Cliente',
    receivedBy: 'Recepción',
    phoneNumber: '555',
    deviceType: DeviceType.phone,
    deviceModel: 'Modelo',
    customerReportedIssue: 'Problema',
    physicalCondition: 'Condición',
    technicianAssessment: 'Diagnóstico',
    imagePaths: ['C:/datos/vieja.jpg'],
    dateReceived: DateTime(2026, 1, 1),
  );
}
