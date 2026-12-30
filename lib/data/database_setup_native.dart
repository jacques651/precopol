import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Windows et Linux : sqflite n'a pas d'implémentation native, on passe
/// par FFI. Android, iOS et macOS gardent l'implémentation par défaut.
Future<void> configureDatabaseFactory() async {
  if (!Platform.isWindows && !Platform.isLinux) return;

  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  // Par défaut, FFI écrit dans le dossier courant : on utilise plutôt
  // le dossier de données de l'application.
  final directory = await getApplicationSupportDirectory();
  await databaseFactory.setDatabasesPath(directory.path);
}
