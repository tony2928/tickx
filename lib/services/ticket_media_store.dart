import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tickx/services/app_storage.dart';

class ImageStorageException implements Exception {
  final String message;

  const ImageStorageException(this.message);

  @override
  String toString() => message;
}

/// Resultado de copiar las imágenes de un ticket a su carpeta definitiva.
class MaterializedImages {
  final List<String> paths;
  final List<File> _createdFiles;
  final List<File> _removedFiles;
  final Directory _ticketDirectory;
  final bool _directoryExisted;

  const MaterializedImages._({
    required this.paths,
    required List<File> createdFiles,
    required List<File> removedFiles,
    required Directory ticketDirectory,
    required bool directoryExisted,
  }) : _createdFiles = createdFiles,
       _removedFiles = removedFiles,
       _ticketDirectory = ticketDirectory,
       _directoryExisted = directoryExisted;

  /// Borra las copias nuevas si la escritura en la base de datos falla.
  Future<void> rollbackNewCopies() async {
    for (final file in _createdFiles) {
      await TicketMediaStore._deleteIfExists(file);
    }
    await _removeDirectoryIfEmpty();
  }

  /// Borra las imágenes anteriores que el usuario quitó y ya no se usan.
  Future<void> cleanupRemovedFiles() async {
    for (final file in _removedFiles) {
      await TicketMediaStore._deleteIfExists(file);
    }
    await _removeDirectoryIfEmpty();
  }

  Future<void> _removeDirectoryIfEmpty() async {
    if (_directoryExisted) {
      return;
    }
    try {
      if (await _ticketDirectory.exists() &&
          await _ticketDirectory.list().isEmpty) {
        await _ticketDirectory.delete();
      }
    } catch (_) {
      // La limpieza de carpetas vacías no debe invalidar el ticket guardado.
    }
  }
}

/// Guarda copias propias de las fotos dentro de la carpeta de datos de TickX.
class TicketMediaStore {
  static const String mediaFolderName = 'media';
  static const Set<String> supportedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  static Future<MaterializedImages> materialize({
    required String ticketId,
    required List<String> imagePaths,
    required List<String> previousPaths,
  }) async {
    final dataDirectory = await AppStorage.dataDirectory();
    final mediaRoot = p.join(dataDirectory.path, mediaFolderName);
    final ticketDirectory = Directory(
      p.join(mediaRoot, _safeSegment(ticketId)),
    );
    final ticketDirectoryExisted = await ticketDirectory.exists();
    final finalPaths = <String>[];
    final createdFiles = <File>[];

    try {
      for (var index = 0; index < imagePaths.length; index++) {
        final sourcePath = imagePaths[index];
        final sourceFile = File(sourcePath);
        if (!await sourceFile.exists()) {
          throw ImageStorageException(
            'No se encontró la imagen "${p.basename(sourcePath)}". '
            'Selecciónala de nuevo o quítala del ticket.',
          );
        }

        final normalizedSource = p.normalize(p.absolute(sourcePath));
        if (_isInside(ticketDirectory.path, normalizedSource)) {
          finalPaths.add(normalizedSource);
          continue;
        }

        await ticketDirectory.create(recursive: true);

        final extension = _supportedExtension(sourcePath);
        final baseName = _cleanBaseName(sourcePath);
        final destinationPath = await _availableDestination(
          ticketDirectory.path,
          index,
          baseName,
          extension,
        );
        final destinationFile = await sourceFile.copy(destinationPath);
        createdFiles.add(destinationFile);
        finalPaths.add(destinationFile.path);
      }
    } catch (error) {
      for (final file in createdFiles) {
        await _deleteIfExists(file);
      }
      if (!ticketDirectoryExisted) {
        await _deleteDirectoryIfEmpty(ticketDirectory);
      }
      if (error is ImageStorageException) {
        rethrow;
      }
      throw ImageStorageException(
        'No se pudieron guardar las imágenes del ticket: $error',
      );
    }

    final removedFiles = <File>[];
    final finalPathKeys = finalPaths.map(_normalizeForCompare).toSet();
    for (final oldPath in previousPaths) {
      final normalizedOldPath = p.normalize(p.absolute(oldPath));
      if (_isInside(ticketDirectory.path, normalizedOldPath) &&
          !finalPathKeys.contains(_normalizeForCompare(normalizedOldPath))) {
        removedFiles.add(File(normalizedOldPath));
      }
    }

    return MaterializedImages._(
      paths: finalPaths,
      createdFiles: createdFiles,
      removedFiles: removedFiles,
      ticketDirectory: ticketDirectory,
      directoryExisted: ticketDirectoryExisted,
    );
  }

  static Future<String> _availableDestination(
    String directoryPath,
    int index,
    String baseName,
    String extension,
  ) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var suffix = 0;
    while (true) {
      final suffixText = suffix == 0 ? '' : '_$suffix';
      final candidate = p.join(
        directoryPath,
        '${stamp}_${index}_$baseName$suffixText$extension',
      );
      if (!await File(candidate).exists()) {
        return candidate;
      }
      suffix++;
    }
  }

  static String _safeSegment(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return cleaned.isEmpty ? 'ticket' : cleaned;
  }

  static String _cleanBaseName(String path) {
    final raw = p.basenameWithoutExtension(path);
    final cleaned = raw
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) {
      return 'imagen';
    }
    return cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
  }

  static String _supportedExtension(String path) {
    final extension = p.extension(path).toLowerCase();
    return supportedExtensions.contains(extension) ? extension : '.img';
  }

  static bool _isInside(String directoryPath, String filePath) {
    final root = _normalizeForCompare(directoryPath);
    final candidate = _normalizeForCompare(filePath);
    return p.isWithin(root, candidate);
  }

  static String _normalizeForCompare(String value) {
    final normalized = p.normalize(p.absolute(value));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Si otro proceso mantiene el archivo abierto, se ignorará la limpieza.
    }
  }

  static Future<void> _deleteDirectoryIfEmpty(Directory directory) async {
    try {
      if (await directory.exists() && await directory.list().isEmpty) {
        await directory.delete();
      }
    } catch (_) {
      // Limpieza best-effort.
    }
  }
}
