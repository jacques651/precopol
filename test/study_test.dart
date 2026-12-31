import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/progress_repository.dart';
import 'package:police_concours_bf/data/repositories/study_dashboard.dart';
import 'package:police_concours_bf/data/repositories/study_repository.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/study.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

StudyLog _studied(List<DateTime> days) => days.fold(
    const StudyLog(), (log, day) => log.withActivity(StudyLog.flashcard, day));

ThemeStatus _theme(int id,
        {int answered = 0, double rate = 0, String? last, int available = 5}) =>
    (
      id: id,
      available: available,
      answered: answered,
      rate: rate,
      lastPracticed: last
    );

void main() {
  final today = DateTime(2027, 3, 1, 23, 30);

  group('série de jours', () {
    test('compte les jours d\'affilée, à cheval sur deux mois', () {
      final log =
          _studied([today, DateTime(2027, 2, 28), DateTime(2027, 2, 27)]);
      expect(log.streak(today), 3);
    });

    test('reste en cours tant que la journée n\'est pas finie', () {
      expect(_studied([DateTime(2027, 2, 28)]).streak(today), 1);
      expect(_studied([DateTime(2027, 2, 27)]).streak(today), 0);
    });
  });

  test('le compte à rebours ne dépend pas de l\'heure', () {
    expect(daysBetween(today, DateTime(2027, 3, 2)), 1);
    expect(daysBetween(today, DateTime(2027, 3, 1)), 0);
  });

  group('thème du jour', () {
    test('un thème faible passe avant un thème jamais commencé', () {
      expect(
          pickTheme([
            _theme(1),
            _theme(2, answered: 10, rate: 90, last: '2027-01-01'),
            _theme(3, answered: 10, rate: 40, last: '2027-02-01'),
          ]),
          3);
    });

    test('ignore les thèmes sans question', () {
      expect(pickTheme([_theme(1, available: 0), _theme(2)]), 2);
      expect(pickTheme([_theme(1, available: 0)]), isNull);
    });

    test('alterne entre les thèmes faibles', () {
      expect(
          pickTheme([
            _theme(1, answered: 5, rate: 10, last: '2027-02-28'),
            _theme(2, answered: 5, rate: 60, last: '2027-02-20'),
          ]),
          2);
    });
  });

  test('le carnet garde ses données une fois enregistré', () {
    final log = StudyLog(examDate: DateTime(2027, 6, 5))
        .withPlan(const StudyPlan(date: '2027-03-01', themeId: 2))
        .withActivity(
            StudyLog.quiz(2),
            today,
            const StudyResult(
                title: 'Thème', correct: 1, total: 2, date: '2027-03-01'));
    final copy = StudyLog.fromJson(
        (jsonDecode(jsonEncode(log.toJson())) as Map).cast<String, Object?>());
    expect(copy.toJson(), log.toJson());
    expect(copy.isDone(StudyLog.quiz(2), today), isTrue);
  });

  group('avec la base', () {
    late Directory directory;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
    });

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('preco_pn_study_');
      await databaseFactory.setDatabasesPath(directory.path);
    });

    tearDown(() async {
      await AppDatabase.instance.close();
      await directory.delete(recursive: true);
    });

    Future<StudyDashboard> load(DateTime now) => StudyDashboard.load(
          userId: 'u1',
          cycle: Cycle.officier,
          concoursType: ConcoursType.professionnel,
          now: now,
        );

    test('le programme ne change pas dans la journée', () async {
      final now = DateTime.now();
      final before = await load(now);
      expect(before.quizTheme, isNotNull);
      expect(before.flashcard, isNotNull);
      expect(before.course, isNotNull);
      expect(before.quizCount, greaterThan(0));

      final theme = before.quizTheme!.id;
      await ProgressRepository().recordBatch(
          userId: 'u1', categoryId: theme, answered: 10, correct: 10);
      await StudyRepository().record('u1', StudyLog.quiz(theme));

      final after = await load(now);
      expect(after.quizTheme!.id, theme);
      expect(after.log.isDone(StudyLog.quiz(theme), now), isTrue);
      expect(after.weak, isEmpty);

      final tomorrow =
          await load(DateTime(now.year, now.month, now.day + 1, 8));
      expect(tomorrow.quizTheme!.id, isNot(theme));
    });

    test('deux enregistrements simultanés sont gardés', () async {
      final study = StudyRepository();
      await Future.wait([
        study.record('u1', StudyLog.flashcard),
        study.record('u1', StudyLog.course),
        study.setExamDate('u1', DateTime(2027, 6, 5)),
      ]);
      final log = await study.load('u1');
      expect(log.isDone(StudyLog.flashcard, DateTime.now()), isTrue);
      expect(log.isDone(StudyLog.course, DateTime.now()), isTrue);
      expect(log.examDate, DateTime(2027, 6, 5));
    });

    test('le carnet suit le profil vers son compte, puis s\'efface', () async {
      final db = await AppDatabase.instance.database;
      final study = StudyRepository();
      await study.record('local', StudyLog.flashcard);
      await study.record('compte', StudyLog.course);
      await StudyRepository.move(db, from: 'local', to: 'compte');
      final log = await study.load('compte');
      expect(log.isDone(StudyLog.flashcard, DateTime.now()), isTrue);
      expect(log.isDone(StudyLog.course, DateTime.now()), isTrue);
      expect((await study.load('local')).days, isEmpty);

      await StudyRepository.erase(db, 'compte');
      expect((await study.load('compte')).days, isEmpty);
    });
  });
}
