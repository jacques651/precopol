import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/local_backup.dart';
import 'package:police_concours_bf/data/repositories/settings_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory folder;
  final backup = LocalBackup();
  final settings = SettingsRepository();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('preco_sauvegarde');
    await databaseFactory.setDatabasesPath(folder.path);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await folder.delete(recursive: true);
  });

  Future<List<Object?>> names() async => [
        for (final row in await (await AppDatabase.instance.database)
            .query('participants', orderBy: 'name'))
          row['name'],
      ];

  Future<void> add(String name) async =>
      (await AppDatabase.instance.database).insert(
          'participants', {'id': name, 'name': name, 'concours_type': 'PRO'});

  test('la restauration ramène toutes les tables à la copie', () async {
    final db = await AppDatabase.instance.database;
    await add('Awa');
    final copy = await backup.export();
    final before = (jsonDecode(copy) as Map)['tables'] as Map;

    await add('Issa');
    await db.delete('options');
    await db.delete('questions');
    await backup.restore(copy);

    expect(await names(), ['Awa']);
    final after = (jsonDecode(await backup.export()) as Map)['tables'] as Map;
    expect(after, before);
    expect((before['questions'] as List), isNotEmpty);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test(
      'la clé de l\'assistant et le mot de passe admin restent hors de la copie',
      () async {
    await settings.set(SettingsRepository.kApiKey, 'cle-secrete');
    await settings.set('admin_password_hash', 'sel:EMPREINTE');
    await settings.set('content_sync_cursor', '12');
    final copy = await backup.export();
    expect(copy, isNot(contains('cle-secrete')));
    expect(copy, isNot(contains('EMPREINTE')));

    await settings.set('content_sync_cursor', '40');
    await backup.restore(copy);
    expect(await settings.get(SettingsRepository.kApiKey), 'cle-secrete');
    // Sinon les contenus publiés depuis la copie ne reviendraient jamais.
    expect(await settings.get('content_sync_cursor'), '12');
  });

  test('une copie faite sous l\'ancien nom reste lisible', () async {
    await add('Awa');
    final copy = jsonDecode(await backup.export()) as Map<String, dynamic>;
    expect(copy['application'], 'PRECO-POL');
    await add('Issa');
    await backup.restore(jsonEncode({...copy, 'application': 'PRECO-PN'}));
    expect(await names(), ['Awa']);
  });

  test('un fichier refusé ne change rien', () async {
    await add('Awa');
    final copy = jsonDecode(await backup.export()) as Map<String, dynamic>;
    await expectLater(backup.restore('pas du json'), throwsFormatException);
    await expectLater(backup.restore('{}'), throwsFormatException);
    await expectLater(backup.restore(jsonEncode({...copy, 'version': 999})),
        throwsFormatException);
    // Une ligne sans nom est refusée par la base.
    (copy['tables'] as Map)['participants'] = [
      {'id': 'x', 'name': null}
    ];
    await expectLater(
        backup.restore(jsonEncode(copy)), throwsA(isA<DatabaseException>()));
    expect(await names(), ['Awa']);
  });
}
