import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/data/db.dart';
import 'package:tickx/home.dart';
import 'package:tickx/models/ticket.dart';
import 'package:tickx/styles.dart';
import 'package:tickx/widgets/app_notification.dart';
import 'package:tickx/widgets/photo_lightbox.dart';
import 'package:tickx/widgets/ticket_form.dart';

import 'test_helpers.dart';

const String _onePixelPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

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

  testWidgets('filtra la lista por búsqueda y permite limpiar filtros', (
    tester,
  ) async {
    await prepare(tester);
    await tester.runAsync(() async {
      await TicketsDatabase.addTicket(
        sampleTicket(id: 'TX-BUSQ-001', customerName: 'Ana Pérez').copyWith(
          deviceModel: 'Lenovo ThinkPad T14',
          phoneNumber: '555-111-2222',
          receivedBy: 'Luis',
          customerReportedIssue: 'No enciende',
        ),
      );
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-BUSQ-002',
          customerName: 'Carlos Gómez',
          status: 'inProgress',
        ).copyWith(
          deviceModel: 'MacBook Air M2',
          phoneNumber: '555-333-4444',
          receivedBy: 'Sofía',
          customerReportedIssue: 'Bisagra dañada',
        ),
      );
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-BUSQ-003',
          customerName: 'Elena Ruiz',
          status: 'ready',
        ).copyWith(
          deviceType: DeviceType.phone,
          deviceModel: 'Galaxy S23',
          phoneNumber: '555-777-8888',
          receivedBy: 'Marcos',
          customerReportedIssue: 'Pantalla rota',
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const Home(enableMobileUpload: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('3 equipos activos'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Carlos Gómez'), findsOneWidget);
    expect(find.text('Elena Ruiz'), findsOneWidget);

    final searchField = find.byKey(const ValueKey('ticket-list-search'));

    // Buscar por modelo
    await tester.enterText(searchField, 'MacBook');
    await tester.pumpAndSettle();
    expect(find.text('Carlos Gómez'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsNothing);
    expect(find.text('Elena Ruiz'), findsNothing);
    expect(find.text('1 de 3 equipos'), findsOneWidget);

    // Buscar por teléfono
    await tester.enterText(searchField, '777-8888');
    await tester.pumpAndSettle();
    expect(find.text('Elena Ruiz'), findsOneWidget);
    expect(find.text('Carlos Gómez'), findsNothing);

    // Buscar por folio
    await tester.enterText(searchField, 'tx-busq-001');
    await tester.pumpAndSettle();
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Elena Ruiz'), findsNothing);

    // Buscar por quién recibe
    await tester.enterText(searchField, 'Sofía');
    await tester.pumpAndSettle();
    expect(find.text('Carlos Gómez'), findsOneWidget);

    // Buscar por problema reportado
    await tester.enterText(searchField, 'Pantalla rota');
    await tester.pumpAndSettle();
    expect(find.text('Elena Ruiz'), findsOneWidget);

    // Sin coincidencias y botón Limpiar filtros
    await tester.enterText(searchField, 'Inexistente');
    await tester.pumpAndSettle();
    expect(find.text('Sin coincidencias'), findsOneWidget);
    expect(find.text('Limpiar filtros'), findsOneWidget);

    await tester.tap(find.text('Limpiar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('3 equipos activos'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Carlos Gómez'), findsOneWidget);
    expect(find.text('Elena Ruiz'), findsOneWidget);
  });

  testWidgets('filtra por estado con chips y muestra conteos', (tester) async {
    await prepare(tester);
    await tester.runAsync(() async {
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-EST-001',
          customerName: 'Cliente Recibido 1',
          status: 'received',
        ),
      );
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-EST-002',
          customerName: 'Cliente Recibido 2',
          status: 'received',
        ),
      );
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-EST-003',
          customerName: 'Cliente Reparación',
          status: 'inProgress',
        ),
      );
      await TicketsDatabase.addTicket(
        sampleTicket(
          id: 'TX-EST-004',
          customerName: 'Cliente Listo',
          status: 'ready',
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(theme: appTheme, home: const Home(enableMobileUpload: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('4 equipos activos'), findsOneWidget);

    final allChip = find.byKey(const ValueKey('status-filter-all'));
    final receivedChip = find.byKey(const ValueKey('status-filter-received'));
    final inProgressChip = find.byKey(
      const ValueKey('status-filter-inProgress'),
    );
    final readyChip = find.byKey(const ValueKey('status-filter-ready'));

    expect(allChip, findsOneWidget);
    expect(receivedChip, findsOneWidget);
    expect(inProgressChip, findsOneWidget);
    expect(readyChip, findsOneWidget);

    await tester.tap(receivedChip);
    await tester.pumpAndSettle();
    expect(find.text('2 de 4 equipos'), findsOneWidget);
    expect(find.text('Cliente Recibido 1'), findsOneWidget);
    expect(find.text('Cliente Recibido 2'), findsOneWidget);
    expect(find.text('Cliente Reparación'), findsNothing);
    expect(find.text('Cliente Listo'), findsNothing);

    await tester.tap(inProgressChip);
    await tester.pumpAndSettle();
    expect(find.text('1 de 4 equipos'), findsOneWidget);
    expect(find.text('Cliente Reparación'), findsOneWidget);
    expect(find.text('Cliente Recibido 1'), findsNothing);

    await tester.tap(allChip);
    await tester.pumpAndSettle();
    expect(find.text('4 equipos activos'), findsOneWidget);
    expect(find.text('Cliente Recibido 1'), findsOneWidget);
    expect(find.text('Cliente Reparación'), findsOneWidget);
    expect(find.text('Cliente Listo'), findsOneWidget);
  });

  testWidgets('soporta atajos de teclado Ctrl+F, Escape y Ctrl+N', (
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

    // Ctrl+F enfoca el buscador lateral
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final searchField = tester.widget<TextField>(
      find.byKey(const ValueKey('ticket-list-search')),
    );
    expect(searchField.focusNode?.hasFocus, isTrue);

    await tester.enterText(
      find.byKey(const ValueKey('ticket-list-search')),
      'NoExiste',
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin coincidencias'), findsOneWidget);

    // Escape limpia la búsqueda activa
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Ana Pérez'), findsOneWidget);

    // Ctrl+N abre Nuevo Registro de Equipo
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await pumpUntilFound(tester, find.text('Nuevo Registro de Equipo'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo Registro de Equipo'), findsOneWidget);

    // Ctrl+F no roba el foco del formulario activo hacia la lista lateral
    await tester.tap(find.byKey(_nameKey));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(searchField.focusNode?.hasFocus, isFalse);

    // Escape cancela el formulario activo
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Nuevo Registro de Equipo'), findsNothing);
    expect(find.text('Selecciona o registra un equipo'), findsOneWidget);
  });

  testWidgets(
    'ordena por fecha, muestra insignia de fotos y no desborda en 1040x700',
    (tester) async {
      await prepare(tester);
      tester.view.physicalSize = const Size(1040, 700);
      await tester.runAsync(() async {
        await TicketsDatabase.addTicket(
          sampleTicket(
            id: 'TX-ORD-001',
            customerName: 'Cliente Antiguo',
          ).copyWith(
            dateReceived: DateTime(2026, 12, 10, 9, 0),
            imagePaths: const ['foto1.jpg', 'foto2.jpg'],
          ),
        );
        await TicketsDatabase.addTicket(
          sampleTicket(
            id: 'TX-ORD-002',
            customerName: 'Cliente Reciente',
          ).copyWith(dateReceived: DateTime(2026, 12, 14, 15, 30)),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const Home(enableMobileUpload: false),
        ),
      );
      await tester.pumpAndSettle();

      // Recientes primero por defecto
      final recentY = tester.getTopLeft(find.text('Cliente Reciente')).dy;
      final oldY = tester.getTopLeft(find.text('Cliente Antiguo')).dy;
      expect(recentY, lessThan(oldY));

      // Insignia con conteo de fotos en la tarjeta
      final photoIcon = find.byIcon(Icons.photo_camera_outlined);
      expect(photoIcon, findsOneWidget);
      final photoBadge = find
          .ancestor(of: photoIcon, matching: find.byType(Container))
          .first;
      expect(
        find.descendant(of: photoBadge, matching: find.text('2')),
        findsOneWidget,
      );

      // Cambiar a antiguos primero
      await tester.tap(find.text('Recientes primero'));
      await tester.pumpAndSettle();
      expect(find.text('Antiguos primero'), findsOneWidget);

      final recentYAfter = tester.getTopLeft(find.text('Cliente Reciente')).dy;
      final oldYAfter = tester.getTopLeft(find.text('Cliente Antiguo')).dy;
      expect(oldYAfter, lessThan(recentYAfter));
    },
  );

  testWidgets(
    'abre PhotoLightbox, navega, hace zoom, cierra y maneja imagen rota',
    (tester) async {
      final storage = await prepare(tester);
      late String validImagePath;
      late String missingImagePath;

      await tester.runAsync(() async {
        final imageFile = File(p.join(storage.root.path, 'foto-uno.png'));
        await imageFile.writeAsBytes(base64Decode(_onePixelPngBase64));
        validImagePath = imageFile.path;
        missingImagePath = p.join(storage.root.path, 'foto-rota.jpg');

        await TicketsDatabase.addTicket(
          sampleTicket(
            id: 'TX-FOTO-001',
            customerName: 'Sofía Castro',
          ).copyWith(imagePaths: [validImagePath, missingImagePath]),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const Home(enableMobileUpload: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Sofía Castro'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Ampliar foto-uno.png'));
      await tester.pumpAndSettle();

      expect(find.byType(PhotoLightbox), findsOneWidget);
      expect(find.text('1 de 2'), findsOneWidget);
      expect(find.text('foto-uno.png'), findsWidgets);
      expect(find.text('100%'), findsOneWidget);

      // Controles de zoom
      await tester.tap(find.byTooltip('Acercar'));
      await tester.pumpAndSettle();
      expect(find.text('125%'), findsOneWidget);

      await tester.tap(find.byTooltip('Alejar'));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byTooltip('Acercar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Restablecer zoom'));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);

      // Siguiente hacia imagen faltante/dañada
      await tester.tap(find.byTooltip('Siguiente'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 2'), findsOneWidget);
      await pumpUntilFound(tester, find.text('No se pudo cargar la imagen'));
      expect(find.text('El archivo no existe o está dañado.'), findsOneWidget);

      // Navegación con teclado (ArrowLeft / ArrowRight) y botón Anterior
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 de 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('2 de 2'), findsOneWidget);

      await tester.tap(find.byTooltip('Anterior'));
      await tester.pumpAndSettle();
      expect(find.text('1 de 2'), findsOneWidget);

      // Cerrar con botón Cerrar
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoLightbox), findsNothing);

      // Reabrir y cerrar con Escape
      await tester.tap(find.byTooltip('Ampliar foto-uno.png'));
      await tester.pumpAndSettle();
      expect(find.byType(PhotoLightbox), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(PhotoLightbox), findsNothing);
      expect(find.text('Ticket: TX-FOTO-001'), findsOneWidget);
    },
  );

  testWidgets(
    'actualiza estado desde pipeline y menú en detalle y copia el folio',
    (tester) async {
      await prepare(tester);
      await tester.runAsync(() async {
        await TicketsDatabase.addTicket(
          sampleTicket(
            id: 'TX-DET-001',
            customerName: 'Lucía Vega',
            status: 'received',
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const Home(enableMobileUpload: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lucía Vega'));
      await tester.pumpAndSettle();

      // Copiar folio desde el chip de ID
      await tester.tap(find.text('Ticket: TX-DET-001'));
      await pumpUntilFound(
        tester,
        find.textContaining('Folio copiado: TX-DET-001'),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Folio copiado: TX-DET-001'), findsNothing);

      // Cambiar estado haciendo clic en una etapa del pipeline interactivo
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Cambiar estado a En reparación'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(
        TicketsDatabase.activeTickets.single.status,
        RepairStatus.inProgress,
      );
      expect(find.byTooltip('Estado actual: En reparación'), findsOneWidget);

      // Cambiar estado desde el menú desplegable del encabezado
      await tester.tap(find.byTooltip('Cambiar estado de reparación'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(PopupMenuItem<RepairStatus>),
          matching: find.text('Listo para entregar'),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (TicketsDatabase.activeTickets.single.status == RepairStatus.ready) {
          break;
        }
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
        });
      }
      await tester.pumpAndSettle();
      expect(TicketsDatabase.activeTickets.single.status, RepairStatus.ready);
      expect(
        find.byTooltip('Estado actual: Listo para entregar'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'edita un ticket desde Home, cambia tipo de dispositivo y guarda cambios',
    (tester) async {
      await prepare(tester);
      await tester.runAsync(() async {
        await TicketsDatabase.addTicket(
          sampleTicket(id: 'TX-EDIT-001', customerName: 'Mario Díaz'),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: const Home(enableMobileUpload: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mario Díaz'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('Editar Registro'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TicketForm),
          matching: find.text('TX-EDIT-001'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Computadora de escritorio'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(_nameKey), 'Mario Díaz Actualizado');
      await tester.enterText(find.byKey(_modelKey), 'Dell OptiPlex 7090');

      final saveButton = find.widgetWithText(FilledButton, 'Guardar Cambios');
      await tester.runAsync(() async {
        await tester.tap(saveButton);
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pumpAndSettle();

      expect(find.text('Editar Registro'), findsNothing);
      expect(find.text('Mario Díaz Actualizado'), findsWidgets);
      expect(find.text('Computadora de escritorio'), findsWidgets);
      expect(find.text('Dell OptiPlex 7090'), findsWidgets);

      final updated = TicketsDatabase.activeTickets.single;
      expect(updated.customerName, 'Mario Díaz Actualizado');
      expect(updated.deviceType, DeviceType.desktop);
      expect(updated.deviceModel, 'Dell OptiPlex 7090');
    },
  );

  testWidgets('AppNotification se cierra inmediatamente al pulsar Cerrar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () {
                  AppNotification.show(
                    context,
                    message: 'Aviso de prueba inmediato',
                    type: AppNotificationType.success,
                    duration: const Duration(seconds: 10),
                  );
                },
                child: const Text('Mostrar aviso'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mostrar aviso'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Aviso de prueba inmediato'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();

    expect(find.text('Aviso de prueba inmediato'), findsNothing);
  });
}
