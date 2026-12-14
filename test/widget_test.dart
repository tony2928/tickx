import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tickx/data/db.dart';
import 'package:tickx/home.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/ticket_form.dart';

import 'test_helpers.dart';

const _nameKey = ValueKey('ticket-field-Nombre del Cliente');
const _phoneKey = ValueKey('ticket-field-Teléfono');
const _receivedByKey = ValueKey('ticket-field-Quién recibe el dispositivo');
const _modelKey = ValueKey('ticket-field-Modelo del dispositivo');
const _issueKey = ValueKey('ticket-field-Problema Reportado (Cliente)');
const _conditionKey = ValueKey(
  'ticket-field-Ej: Bisagras rotas, cargador incluido, sin batería',
);
const _assessmentKey = ValueKey('ticket-field-Problemas que vemos al recibir');

void main() {
  Future<TestStorage> prepare(WidgetTester tester) async {
    late TestStorage storage;
    await tester.runAsync(() async {
      storage = await TestStorage.create();
    });
    tester.view.physicalSize = const Size(1600, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        await storage.dispose();
      });
    });
    return storage;
  }

  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    int attempts = 80,
  }) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      await tester.pump();
      if (condition()) {
        return;
      }
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
    }
    fail('La condición no se cumplió después de $attempts intentos.');
  }

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) {
    return pumpUntil(tester, () => finder.evaluate().isNotEmpty);
  }

  testWidgets('muestra un ticket guardado y permite copiar el teléfono', (
    tester,
  ) async {
    await prepare(tester);
    await tester.runAsync(() async {
      await TicketsDatabase.addTicket(sampleTicket());
    });

    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const Home(enableMobileUpload: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('TickX - Equipos Activos'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);

    await tester.tap(find.text('Ana Pérez'));
    await tester.pumpAndSettle();

    expect(find.text('Ticket: TX-PRUEBA-001'), findsOneWidget);
    expect(find.textContaining('555-123-4567'), findsWidgets);

    await tester.tap(find.byTooltip('Copiar teléfono'));
    await pumpUntilFound(
      tester,
      find.textContaining('Teléfono copiado: 555-123-4567'),
    );
    expect(
      find.textContaining('Teléfono copiado: 555-123-4567'),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Archivar'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Ana Pérez'), findsNothing);
    expect(TicketsDatabase.activeTickets, isEmpty);
    expect(TicketsDatabase.archivedTickets, hasLength(1));
  });

  testWidgets('crear desde archivados cambia a activos y guarda el registro', (
    tester,
  ) async {
    await prepare(tester);
    await tester.runAsync(() async {
      final archived = await TicketsDatabase.addTicket(
        sampleTicket(id: 'TX-ARCHIVADO', customerName: 'Cliente Archivado'),
      );
      await TicketsDatabase.setArchived(archived.id, true);
    });

    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const Home(enableMobileUpload: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ver Archivados'));
    await tester.pumpAndSettle();
    expect(find.text('TickX - Equipos Archivados'), findsOneWidget);
    expect(find.text('Cliente Archivado'), findsOneWidget);

    await tester.tap(find.text('Nuevo Equipo'));
    await pumpUntilFound(tester, find.text('Nuevo Registro de Equipo'));
    expect(find.text('TickX - Equipos Activos'), findsOneWidget);
    expect(find.text('Nuevo Registro de Equipo'), findsOneWidget);

    await tester.enterText(find.byKey(_nameKey), 'Cliente Nuevo');
    await tester.enterText(find.byKey(_phoneKey), '555-000-1111');
    await tester.enterText(find.byKey(_receivedByKey), 'Recepción');
    await tester.enterText(find.byKey(_modelKey), 'HP Pavilion');
    await tester.enterText(find.byKey(_issueKey), 'No da imagen');
    await tester.enterText(find.byKey(_conditionKey), 'Cargador incluido');
    await tester.enterText(find.byKey(_assessmentKey), 'Revisar video');

    final saveButton = find.widgetWithText(FilledButton, 'Crear Registro');
    await tester.runAsync(() async {
      await tester.tap(saveButton);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();

    expect(find.text('Nuevo Registro de Equipo'), findsNothing);
    expect(find.text('Cliente Nuevo'), findsWidgets);
    expect(TicketsDatabase.activeTickets, hasLength(1));
    expect(TicketsDatabase.activeTickets.single.customerName, 'Cliente Nuevo');
    expect(TicketsDatabase.archivedTickets, hasLength(1));
    expect(TicketsDatabase.activeTickets.single.id, isNot('TX-ARCHIVADO'));
  });

  testWidgets('el formulario valida, guarda una copia y no muta el original', (
    tester,
  ) async {
    await prepare(tester);
    late RepairTicket original;
    await tester.runAsync(() async {
      original = await TicketsDatabase.addTicket(sampleTicket());
    });
    var cancelCalls = 0;
    final saved = <RepairTicket>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: TicketForm(
            ticketToEdit: original,
            onSave: (ticket) async {
              saved.add(ticket);
              return true;
            },
            onCancel: () => cancelCalls++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(_nameKey), '');
    final saveButton = find.widgetWithText(FilledButton, 'Guardar Cambios');
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Requerido'), findsOneWidget);
    expect(saved, isEmpty);

    await tester.enterText(find.byKey(_nameKey), '  Ana Pérez Editada  ');
    await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
    await tester.pumpAndSettle();
    expect(cancelCalls, 1);
    expect(saved, isEmpty);
    expect(original.customerName, 'Ana Pérez');

    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(saved, hasLength(1));
    expect(saved.single.customerName, 'Ana Pérez Editada');
    expect(saved.single.id, original.id);
    expect(saved.single.dateReceived, original.dateReceived);
    expect(saved.single.status, original.status);
    expect(original.customerName, 'Ana Pérez');
  });
}
