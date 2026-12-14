import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tickx/services/ticket_media_store.dart';

import 'test_helpers.dart';

void main() {
  late TestStorage storage;
  late Directory sourceDirectory;

  setUp(() async {
    storage = await TestStorage.create();
    sourceDirectory = await Directory(
      p.join(storage.root.path, 'originales'),
    ).create(recursive: true);
  });

  tearDown(() async {
    await storage.dispose();
  });

  Future<File> sourceImage(String name, List<int> bytes) async {
    final file = File(p.join(sourceDirectory.path, name));
    await file.writeAsBytes(bytes);
    return file;
  }

  test(
    'copia las imágenes a la carpeta del ticket y permite revertir',
    () async {
      final first = await sourceImage('foto frente.png', [1, 2, 3, 4]);
      final second = await sourceImage('foto atrás.jpg', [5, 6, 7]);

      final result = await TicketMediaStore.materialize(
        ticketId: 'TX-1',
        imagePaths: [first.path, second.path],
        previousPaths: const [],
      );

      expect(result.paths, hasLength(2));
      expect(result.paths[0], isNot(first.path));
      expect(result.paths[1], isNot(second.path));
      for (final path in result.paths) {
        expect(
          p.isWithin(
            p.join(storage.root.path, 'tickx_data', 'media', 'TX-1'),
            path,
          ),
          isTrue,
        );
        expect(await File(path).exists(), isTrue);
      }
      expect(await File(result.paths[0]).readAsBytes(), [1, 2, 3, 4]);
      expect(await File(result.paths[1]).readAsBytes(), [5, 6, 7]);

      // Los originales no se tocan.
      expect(await first.exists(), isTrue);
      expect(await second.exists(), isTrue);

      await result.rollbackNewCopies();
      for (final path in result.paths) {
        expect(await File(path).exists(), isFalse);
      }
      expect(await first.exists(), isTrue);
    },
  );

  test(
    'conserva imágenes existentes y borra solo las quitadas al guardar',
    () async {
      final first = await sourceImage('a.png', [1]);
      final second = await sourceImage('b.png', [2]);
      final third = await sourceImage('c.webp', [3]);

      final initial = await TicketMediaStore.materialize(
        ticketId: 'TX-2',
        imagePaths: [first.path, second.path],
        previousPaths: const [],
      );
      await initial.cleanupRemovedFiles();

      final updated = await TicketMediaStore.materialize(
        ticketId: 'TX-2',
        imagePaths: [third.path, initial.paths[0]],
        previousPaths: initial.paths,
      );

      expect(updated.paths, hasLength(2));
      expect(updated.paths[1], initial.paths[0]);
      expect(await File(updated.paths[1]).exists(), isTrue);
      expect(await File(initial.paths[1]).exists(), isTrue);

      await updated.cleanupRemovedFiles();
      expect(await File(initial.paths[1]).exists(), isFalse);
      expect(await File(initial.paths[0]).exists(), isTrue);
      expect(await File(initial.paths[0]).readAsBytes(), [1]);
      expect(await File(updated.paths[0]).readAsBytes(), [3]);
    },
  );

  test('revierte copias previas si una imagen ya no existe', () async {
    final valid = await sourceImage('valida.png', [9]);
    final missingPath = p.join(sourceDirectory.path, 'perdida.png');

    await expectLater(
      TicketMediaStore.materialize(
        ticketId: 'TX-3',
        imagePaths: [valid.path, missingPath],
        previousPaths: const [],
      ),
      throwsA(isA<ImageStorageException>()),
    );

    final ticketDirectory = Directory(
      p.join(storage.root.path, 'tickx_data', 'media', 'TX-3'),
    );
    expect(await ticketDirectory.exists(), isFalse);
  });
}
