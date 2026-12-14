import 'dart:io';

import 'package:tickx/data/db.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/services/app_storage.dart';

class TestStorage {
  final Directory root;

  TestStorage._(this.root);

  static Future<TestStorage> create() async {
    final root = await Directory.systemTemp.createTemp('tickx_test_');
    AppStorage.setRootForTesting(root);
    return TestStorage._(root);
  }

  Future<void> dispose() async {
    await TicketsDatabase.resetForTesting();
    AppStorage.clearRootOverride();
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  }
}

RepairTicket sampleTicket({
  String id = 'TX-PRUEBA-001',
  String customerName = 'Ana Pérez',
  String status = 'received',
}) {
  return RepairTicket(
    id: id,
    customerName: customerName,
    receivedBy: 'Luis',
    phoneNumber: '555-123-4567',
    deviceType: DeviceType.laptop,
    deviceModel: 'Lenovo ThinkPad T14',
    customerReportedIssue: 'No enciende',
    physicalCondition: 'Cargador incluido, bisagra derecha floja',
    technicianAssessment: 'Sin respuesta al presionar el botón de encendido',
    imagePaths: const [],
    dateReceived: DateTime(2026, 12, 14, 10, 30),
    status: RepairStatus.values.firstWhere(
      (value) => value.name == status,
      orElse: () => RepairStatus.received,
    ),
  );
}
