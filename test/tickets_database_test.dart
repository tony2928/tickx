import 'package:flutter_test/flutter_test.dart';
import 'package:tickx/data/db.dart';
import 'package:tickx/models/ticket.dart';

import 'test_helpers.dart';

void main() {
  late TestStorage storage;

  setUp(() async {
    storage = await TestStorage.create();
  });

  tearDown(() async {
    await storage.dispose();
  });

  test('genera IDs únicos aunque se creen varios tickets vacíos', () async {
    final first = await TicketsDatabase.addTicket(sampleTicket(id: ''));
    final second = await TicketsDatabase.addTicket(
      sampleTicket(id: '', customerName: 'Carlos'),
    );

    expect(first.id, isNotEmpty);
    expect(second.id, isNotEmpty);
    expect(first.id, isNot(second.id));
    expect(TicketsDatabase.activeTickets, hasLength(2));
  });

  test('no sobrescribe un ticket si recibe un ID repetido', () async {
    await TicketsDatabase.addTicket(sampleTicket(id: 'TX-FIJO'));
    final second = await TicketsDatabase.addTicket(
      sampleTicket(id: 'TX-FIJO', customerName: 'Otro cliente'),
    );

    expect(second.id, isNot('TX-FIJO'));
    expect(TicketsDatabase.activeTickets, hasLength(2));
    final names = TicketsDatabase.activeTickets
        .map((ticket) => ticket.customerName)
        .toSet();
    expect(names, {'Ana Pérez', 'Otro cliente'});
  });

  test('guarda, actualiza estado, archiva y reabre la base', () async {
    final created = await TicketsDatabase.addTicket(sampleTicket(id: ''));
    final updated = created.copyWith(
      customerName: 'Ana Pérez Actualizada',
      status: RepairStatus.inProgress,
      imagePaths: ['C:/datos/foto.jpg'],
    );
    await TicketsDatabase.updateTicket(updated);
    await TicketsDatabase.setArchived(updated.id, true);

    await TicketsDatabase.resetForTesting();
    await TicketsDatabase.init();

    expect(TicketsDatabase.activeTickets, isEmpty);
    expect(TicketsDatabase.archivedTickets, hasLength(1));
    final reopened = TicketsDatabase.archivedTickets.single;
    expect(reopened.id, updated.id);
    expect(reopened.customerName, 'Ana Pérez Actualizada');
    expect(reopened.status, RepairStatus.inProgress);
    expect(reopened.isArchived, isTrue);
    expect(reopened.imagePaths, ['C:/datos/foto.jpg']);

    await TicketsDatabase.setArchived(reopened.id, false);
    expect(TicketsDatabase.activeTickets, hasLength(1));
    expect(TicketsDatabase.archivedTickets, isEmpty);
  });

  test('elimina un ticket de memoria y de la base', () async {
    final created = await TicketsDatabase.addTicket(
      sampleTicket(id: 'TX-BORRAR'),
    );
    await TicketsDatabase.deleteTicket(created.id);
    expect(TicketsDatabase.activeTickets, isEmpty);

    await TicketsDatabase.resetForTesting();
    await TicketsDatabase.init();
    expect(TicketsDatabase.activeTickets, isEmpty);
  });

  test('falla al actualizar un ticket inexistente', () async {
    await expectLater(
      TicketsDatabase.updateTicket(sampleTicket(id: 'NO-EXISTE')),
      throwsA(isA<StateError>()),
    );
  });
}
