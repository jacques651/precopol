import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Web : sqflite n'a pas d'implémentation navigateur.
///
/// On utilise SQLite en WebAssembly (`web/sqlite3.wasm` et
/// `web/sqflite_sw.js`), avec des données conservées dans le navigateur.
/// Ces deux fichiers se régénèrent après une mise à jour du paquet avec
/// `dart run sqflite_common_ffi_web:setup --force`.
Future<void> configureDatabaseFactory() async {
  databaseFactory = databaseFactoryFfiWeb;
}
