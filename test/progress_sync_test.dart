import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/content_importer.dart';
import 'package:police_concours_bf/data/progress_sync.dart';
import 'package:police_concours_bf/data/repositories/progress_repository.dart';
import 'package:police_concours_bf/data/repositories/study_repository.dart';
import 'package:police_concours_bf/data/repositories/user_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur : totaux par compte et par appareil, comme la vraie fonction.
class _Server extends Fake implements AccountService {
  final totals = <(String, String), Map<int, (int, int)>>{};
  var me = 'awa';
  var online = true;

  /// Carnets, gardés en texte comme sur le vrai serveur.
  final logs = <String, (int, String)>{};

  /// Simule un autre appareil qui écrit juste avant l'envoi.
  void Function()? beforeSave;

  @override
  Future<({int version, Map<String, Object?> log})?> studyLog() async {
    final row = logs[me];
    return row == null
        ? null
        : (
            version: row.$1,
            log: (jsonDecode(row.$2) as Map).cast<String, Object?>()
          );
  }

  @override
  Future<int> saveStudyLog(int seen, Map<String, Object?> log) async {
    beforeSave?.call();
    beforeSave = null;
    if ((logs[me]?.$1 ?? 0) != seen) return 0;
    logs[me] = (seen + 1, jsonEncode(log));
    return seen + 1;
  }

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

  group('carnet de révision', () {
    final study = StudyRepository();
    Future<StudyLog> log() => study.load(server.me);
    Future<void> exchange() => sync.sync(force: true);

    /// Contenu commun aux deux appareils, sous un numéro propre à chacun.
    Future<void> shared(String kind, int id, String key) async {
      final db = await AppDatabase.instance.database;
      await db.insert('content_sync',
          {'kind': kind, 'local_id': id, 'key': key, 'synced': '{}'});
    }

    Future<void> phone() async {
      await device('telephone');
      await shared('question', 9001, 'q-a');
      await shared('question', 9002, 'q-b');
      await shared('knowledge', 9001, 'c-a');
    }

    Future<void> computer() async {
      await device('ordinateur');
      await shared('question', 7001, 'q-a');
      await shared('knowledge', 7001, 'c-a');
    }

    test('erreurs, cours et résultats suivent malgré des numéros différents',
        () async {
      await phone();
      await study.record(server.me, StudyLog.course(9001),
          answers: {9001: false, 9002: false, 5: false},
          result: const StudyResult(
              title: 'Droit', correct: 1, total: 3, date: '2026-12-31T10'));
      await study.setExamDate(server.me, DateTime(2027, 6, 1));
      await exchange();
      // La question 5 n'existe que sur ce téléphone : elle y reste.
      expect((await log()).mistakes.toSet(), {9001, 9002, 5});

      await computer();
      await exchange();
      final received = await log();
      expect(received.mistakes, [7001]);
      expect(received.wasDone(StudyLog.course(7001)), isTrue);
      expect(received.results.single.title, 'Droit');
      expect(received.examDate, DateTime(2027, 6, 1));

      // Corrigée ici, l'erreur disparaît du téléphone, et elle seule.
      await study.record(server.me, StudyLog.review, answers: {7001: true});
      await exchange();
      await device('telephone');
      await exchange();
      await exchange();
      final back = await log();
      expect(back.mistakes.toSet(), {9002, 5});
      expect(back.wasDone(StudyLog.review), isTrue);
      expect(back.results, hasLength(1));

      // Une question reçue plus tard ne passe pas pour une erreur corrigée.
      await device('ordinateur');
      await shared('question', 7002, 'q-b');
      await exchange();
      expect((await log()).mistakes, [7002]);
    });

    test('deux envois simultanés ne se remplacent pas', () async {
      await phone();
      await study.record(server.me, StudyLog.mixedQuiz);
      server.beforeSave = () => server.logs[server.me] = (
            1,
            jsonEncode({
              'days': {
                '2026-01-02': ['examen']
              },
              'erreurs': ['q-a'],
            })
          );
      await exchange();
      final merged = await log();
      expect(merged.mistakes, [9001]);
      expect(merged.wasDone(StudyLog.exam), isTrue);
      expect(merged.wasDone(StudyLog.mixedQuiz), isTrue);
      expect(server.logs[server.me]!.$1, 2);
      // Rien de nouveau : aucun envoi.
      await exchange();
      expect(server.logs[server.me]!.$1, 2);
    });

    test('la date du concours peut être retirée partout', () async {
      await phone();
      await study.setExamDate(server.me, DateTime(2027, 6, 1));
      await exchange();
      await computer();
      await exchange();
      await study.setExamDate(server.me, null);
      await exchange();
      await device('telephone');
      await exchange();
      expect((await log()).examDate, isNull);
    });
  });
}
