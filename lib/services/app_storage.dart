import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resuelve la carpeta donde TickX guarda su base de datos e imágenes.
///
/// En producción se usa la carpeta de soporte de la aplicación. En pruebas se
/// puede fijar una carpeta temporal con [setRootForTesting].
class AppStorage {
  static const String dataFolderName = 'tickx_data';
  static Directory? _rootOverride;

  static Future<Directory> dataDirectory() async {
    final root = _rootOverride ?? await getApplicationSupportDirectory();
    final directory = Directory(p.join(root.path, dataFolderName));
    await directory.create(recursive: true);
    return directory;
  }

  static void setRootForTesting(Directory directory) {
    _rootOverride = directory;
  }

  static void clearRootOverride() {
    _rootOverride = null;
  }
}
