import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Copie des données de l'appareil dans un fichier, et retour à cette copie.
///
/// Les réglages n'y figurent pas : ils contiennent la clé de l'assistant et le
/// l'empreinte du mot de passe administrateur.
class LocalBackup {
  static const _app = 'PRECO-POL';

  /// Nom des copies faites avant le changement de nom.
  static const _formerApp = 'PRECO-PN';
  static const _settingsTable = 'app_settings';

  /// Repères de réception des contenus : ils doivent suivre les contenus.
  static const _syncKeys = ['content_sync_cursor', 'content_sync_baseline'];

  Future<List<String>> _tables(DatabaseExecutor db) async => [
        for (final row in await db
            .rawQuery("SELECT name FROM sqlite_master WHERE type = 'table' "
                "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'"))
          if (row['name'] != _settingsTable) row['name']! as String,
      ];

  Future<String> export() async {
    final db = await AppDatabase.instance.database;
    final version = await db.getVersion();
    return db.transaction((txn) async => jsonEncode({
          'application': _app,
          'version': version,
          'date': DateTime.now().toIso8601String(),
          'reperes': await txn.query(_settingsTable,
              columns: ['key', 'value'],
              where: 'key IN (?, ?)',
              whereArgs: _syncKeys),
          'tables': {
            for (final table in await _tables(txn))
              table: await txn.query(table),
          },
        }));
  }

  /// Vérifie le fichier sans rien modifier. Renvoie la date de la sauvegarde.
  Future<DateTime?> check(String content) async =>
      DateTime.tryParse('${(await _read(content))['date']}');

  /// Remplace toutes les données, ou aucune si une ligne est refusée.
  Future<void> restore(String content) async {
    final backup = await _read(content);
    final saved = backup['tables'] as Map<String, dynamic>;
    final db = await AppDatabase.instance.database;
    await db.transaction((txn) async {
      // Les liens entre tables sont vérifiés à la fin.
      await txn.execute('PRAGMA defer_foreign_keys = ON');
      final tables = await _tables(txn);
      for (final table in tables) {
        await txn.delete(table);
      }
      await txn.delete(_settingsTable,
          where: 'key IN (?, ?)', whereArgs: _syncKeys);
      for (final table in tables) {
        final columns = {
          for (final row in await txn.rawQuery('PRAGMA table_info("$table")'))
            row['name'],
        };
        final batch = txn.batch();
        for (final row in (saved[table] as List? ?? const [])) {
          batch.insert(table, {
            for (final cell in (row as Map<String, dynamic>).entries)
              if (columns.contains(cell.key)) cell.key: cell.value,
          });
        }
        await batch.commit(noResult: true);
      }
      for (final row in (backup['reperes'] as List? ?? const [])) {
        final mark = row as Map<String, dynamic>;
        if (_syncKeys.contains(mark['key'])) {
          await txn.insert(
              _settingsTable, {'key': mark['key'], 'value': mark['value']});
        }
      }
    });
  }

  Future<Map<String, dynamic>> _read(String content) async {
    Object? data;
    try {
      data = jsonDecode(content);
    } on FormatException {
      data = null;
    }
    if (data is! Map<String, dynamic> ||
        (data['application'] != _app && data['application'] != _formerApp) ||
        data['version'] is! int ||
        data['tables'] is! Map<String, dynamic>) {
      throw const FormatException(
          'Ce fichier n\'est pas une sauvegarde de PRECO-POL.');
    }
    final db = await AppDatabase.instance.database;
    if ((data['version'] as int) > await db.getVersion()) {
      throw const FormatException('Cette sauvegarde vient d\'une version plus '
          'récente. Mettez d\'abord l\'application à jour.');
    }
    return data;
  }
}
