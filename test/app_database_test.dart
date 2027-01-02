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

  test('cree la base v27 avec les index des parcours critiques', () async {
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

      expect(version.single['user_version'], 27);
      expect(names, contains('idx_formations_discovery'));
      expect(names, contains('idx_formation_participants_formation'));
      expect(names, contains('idx_payments_formation_participant'));
      expect(names, contains('idx_trainer_applications_status'));
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });

  test('une base déjà installée retrouve les accents des thèmes', () async {
    final directory = await Directory.systemTemp.createTemp('preco_pn_db_');
    final path = '${directory.path}/preco_test.db';
    var database = AppDatabase.forTesting(path);
    try {
      var db = await database.database;
      await db.update('subjects', {'title': 'Matiere Professionnelle'},
          where: 'id = 1');
      await db.update('categories', {'name': 'Deontologie'}, where: 'id = 3');
      await db.update('categories', {'name': 'Nom choisi'}, where: 'id = 5');
      for (final table in ['questions', 'flashcards', 'knowledge_entries']) {
        await db.execute('ALTER TABLE $table DROP COLUMN is_premium');
        await db.execute('ALTER TABLE $table DROP COLUMN premium_locked');
      }
      await db.insert('premium_plans',
          {'id': 'p', 'name': 'Mensuel', 'duration_days': 30, 'price': 2000});
      for (final column in ['audience', 'deleted']) {
        await db.execute('ALTER TABLE premium_plans DROP COLUMN $column');
      }
      for (final column in [
        'audience',
        'plan_name',
        'price',
        'payment_reference'
      ]) {
        await db
            .execute('ALTER TABLE premium_subscriptions DROP COLUMN $column');
      }
      await db.execute('PRAGMA user_version = 24');
      await database.close();

      database = AppDatabase.forTesting(path);
      db = await database.database;
      final subjects = await db.query('subjects', orderBy: 'id');
      final themes = await db.query('categories', orderBy: 'id');
      expect(subjects.first['title'], 'Matière professionnelle');
      expect(themes[2]['name'], 'Déontologie');
      expect(themes[4]['name'], 'Nom choisi');
      final plan = (await db.query('premium_plans')).single;
      expect((plan['audience'], plan['deleted']), ('CANDIDAT', 0));
      expect(
          await db.query('premium_subscriptions', columns: ['price']), isEmpty);
      // Les contenus déjà présents restent gratuits.
      for (final table in ['questions', 'flashcards', 'knowledge_entries']) {
        final rows = await db.query(table);
        expect(rows, isNotEmpty);
        expect(rows.every((r) => r['is_premium'] == 0), isTrue);
        expect(rows.every((r) => r['premium_locked'] == 0), isTrue);
      }
    } finally {
      await database.close();
      await directory.delete(recursive: true);
    }
  });
}
