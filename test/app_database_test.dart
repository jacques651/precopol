import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('cree la base v20 avec les index des parcours critiques', () async {
    final directory = await Directory.systemTemp.createTemp('preco_pn_db_');
    final database = AppDatabase.forTesting('${directory.path}/preco_test.db');

    try {
      final db = await database.database;
      final version = await db.rawQuery('PRAGMA user_version');
      final indexes = await db.rawQuery('''
        SELECT name FROM sqlite_master
        WHERE type = 'index' AND name LIKE 'idx_%'
      ''');
      final names = indexes.map((row) => row['name']).toSet();

      expect(version.single['user_version'], 20);
      expect(names, contains('idx_formations_discovery'));
      expect(names, contains('idx_formation_participants_formation'));
      expect(names, contains('idx_payments_formation_participant'));
      expect(names, contains('idx_trainer_applications_status'));
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
