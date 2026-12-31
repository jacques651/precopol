import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/content_importer.dart';
import 'package:police_concours_bf/data/progress_sync.dart';
import 'package:police_concours_bf/data/repositories/progress_repository.dart';
import 'package:police_concours_bf/data/repositories/user_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur : totaux par compte et par appareil, comme la vraie fonction.
class _Server extends Fake implements AccountService {
  final totals = <(String, String), Map<int, (int, int)>>{};
  var me = 'awa';
  var online = true;

  @override
  Future<Account?> cached() async => Account.fromMap({
        'id': me,
        'name': me,
        'cycle': 'OFFICIER',
        'concours_type': 'PRO',
        'role': 'CANDIDAT',
      });

  @override
  Future<List<Map<String, dynamic>>> syncProgress(
      String deviceId, List<Map<String, Object?>> rows) async {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    final mine = totals.putIfAbsent((me, deviceId), () => {});
    for (final row in rows) {
      mine[row['category_id']! as int] =
          (row['answered']! as int, row['correct']! as int);
    }
    final sums = <int, (int, int)>{};
    for (final MapEntry(:key, :value) in totals.entries) {
      if (key.$1 != me || key.$2 == deviceId) continue;
      for (final MapEntry(key: category, value: total) in value.entries) {
        final sum = sums[category] ?? (0, 0);
        sums[category] = (sum.$1 + total.$1, sum.$2 + total.$2);
      }
    }
    return [
      for (final MapEntry(:key, :value) in sums.entries)
        {'category_id': key, 'answered': value.$1, 'correct': value.$2}
    ];
  }
}

void main() {
  late _Server server;
  late Directory root;
  late int category;
  final sync = ProgressSync.instance;
  final progress = ProgressRepository();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  Future<void> device(String name) async {
    await AppDatabase.instance.close();
    final folder = Directory('${root.path}/$name');
    await folder.create();
    await databaseFactory.setDatabasesPath(folder.path);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preco_progres_');
    AccountService.instance = server = _Server();
    await device('telephone');
    final db = await AppDatabase.instance.database;
    category = (await db.query('categories', limit: 1)).first['id']! as int;
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  Future<void> practise(int answered, int correct) => progress.recordBatch(
      userId: server.me,
      categoryId: category,
      answered: answered,
      correct: correct);

  Future<(int, int)> shown([String? user]) async {
    final item = (await progress.progressForUser(user ?? server.me))
        .firstWhere((item) => item.categoryId == category);
    return (item.questionsAnswered, item.correctAnswers);
  }

  test('les progrès de deux appareils s\'additionnent sans doublon', () async {
    await practise(10, 5);
    expect(await sync.sync(force: true), isTrue);
    await sync.sync(force: true);
    expect(await shown(), (10, 5));

    await device('ordinateur');
    await practise(4, 4);
    await sync.sync(force: true);
    await sync.sync(force: true);
    expect(await shown(), (14, 9));

    await device('telephone');
    await practise(10, 10);
    await sync.sync(force: true);
    expect(await shown(), (24, 19));
  });

  test('hors ligne, les progrès partent à la prochaine occasion', () async {
    server.online = false;
    await practise(10, 5);
    expect(await sync.sync(force: true), isFalse);
    expect(await shown(), (10, 5));
    server.online = true;
    await sync.sync(force: true);
    await device('ordinateur');
    await sync.sync(force: true);
    expect(await shown(), (10, 5));
  });

  test('deux comptes sur un même appareil restent séparés', () async {
    await practise(10, 5);
    await sync.sync(force: true);
    server.me = 'issa';
    await sync.sync(force: true);
    expect(await shown(), (0, 0));
    expect(await shown('awa'), (10, 5));
  });

  test('réimporter les contenus ne fait pas perdre les progrès envoyés',
      () async {
    await practise(10, 5);
    await sync.sync(force: true);
    await ContentImporter.importFromAsset(await AppDatabase.instance.database);
    await practise(2, 1);
    await sync.sync(force: true);
    expect(await shown(), (12, 6));
  });

  test('supprimer le compte efface aussi les progrès reçus', () async {
    await practise(10, 5);
    await sync.sync(force: true);
    await device('ordinateur');
    await sync.sync(force: true);
    await UserRepository().erase('awa');
    expect(await shown(), (0, 0));
  });
}
