import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/public_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/content_sync.dart';
import 'package:police_concours_bf/data/premium_access.dart';
import 'package:police_concours_bf/data/repositories/knowledge_repository.dart';
import 'package:police_concours_bf/data/repositories/mock_exam_repository.dart';
import 'package:police_concours_bf/data/repositories/past_paper_repository.dart';
import 'package:police_concours_bf/data/repositories/quiz_repository.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/knowledge_entry.dart';
import 'package:police_concours_bf/models/mock_exam.dart';
import 'package:police_concours_bf/models/past_paper.dart';
import 'package:police_concours_bf/models/shared_content.dart';
import 'package:police_concours_bf/widgets/content_publish_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur : garde la dernière version de chaque contenu.
class _Server extends Fake implements AccountService {
  final contents = <String, SharedContent>{};
  var version = 0;
  var online = true;

  /// Le serveur enregistre, mais sa réponse se perd.
  var loseAnswer = false;

  /// Parties réservées, séparées comme par le vrai serveur.
  final reserved = <String, Map<String, Object?>>{};
  var premium = false;

  @override
  Future<Map<String, Map<String, Object?>>> premiumContents(
      List<String> keys) async {
    if (!online) throw _offline;
    return {
      if (premium)
        for (final key in keys)
          if (reserved[key] case final part?) key: part,
    };
  }

  static const _offline = AccountException('Hors ligne', offline: true);

  @override
  Future<List<SharedContent>> contentsAfter(int after,
      {required int limit}) async {
    if (!online) throw _offline;
    final rows = contents.values.where((c) => c.version > after).toList()
      ..sort((a, b) => a.version.compareTo(b.version));
    return rows.take(limit).toList();
  }

  @override
  Future<void> publishContents(List<SharedContent> items) async {
    if (!online) throw _offline;
    for (final item in items) {
      if (item.payload['is_premium'] == 1) {
        reserved[item.key] = {
          for (final field in const {
            'past_paper': ['correction'],
            'mock_exam': ['statement', 'correction'],
            'knowledge': ['content'],
            'flashcard': ['content'],
            'question': ['question_text', 'explanation', 'options'],
          }[item.kind]!)
            field: item.payload.remove(field),
        };
      }
      contents[item.key] =
          SharedContent.fromMap({...item.toMap(), 'version': ++version});
    }
    if (loseAnswer) throw _offline;
  }
}

void main() {
  late _Server server;
  late Directory root;
  final sync = ContentSync.instance;
  final quiz = QuizRepository();
  final knowledge = KnowledgeRepository();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  /// Passe d'un appareil à l'autre : chacun a sa propre base.
  Future<void> device(String name) async {
    await AppDatabase.instance.close();
    final folder = Directory('${root.path}/$name');
    await folder.create();
    await databaseFactory.setDatabasesPath(folder.path);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preco_contenus_');
    AccountService.instance = server = _Server();
    await device('admin');
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  Future<void> saveQuestion(String text, {int? id, bool isDraft = false}) =>
      quiz.saveQuestion(
        id: id,
        categoryId: 1,
        text: text,
        explanation: 'Parce que.',
        difficulty: 2,
        isDraft: isDraft,
        options: [
          {'text': 'Oui', 'correct': true},
          {'text': 'Non', 'correct': false},
        ],
      );

  Future<List<String>> questions() async =>
      [for (final q in await quiz.adminQuestionsForCategory(1)) q.text];
  Future<int> idOf(String text) async =>
      (await quiz.adminQuestionsForCategory(1))
          .firstWhere((q) => q.text == text)
          .id;

  test('la partie réservée n\'arrive qu\'aux abonnés', () async {
    final papers = PastPaperRepository();
    final exams = MockExamRepository();
    await papers.add(const PastPaper(
        year: 2024,
        title: 'Réservée',
        cycleRestrict: 'OFFICIER',
        statement: 'Énoncé',
        correction: 'Corrigé',
        isPremium: true));
    await exams.add(const MockExam(
        cycle: 'OFFICIER',
        title: 'Blanc',
        statement: 'Sujet',
        correction: 'Solution',
        isPremium: true));
    server.premium = true;
    await sync.publish();
    Future<PastPaper> paper() async => (await papers.adminForCycle('OFFICIER'))
        .firstWhere((p) => p.title == 'Réservée');
    Future<MockExam> exam() async =>
        (await exams.adminForCycle('OFFICIER')).single;

    // Chez l'administrateur, le retour du serveur ne vide rien.
    await sync.pull(isAdmin: true);
    expect((await paper()).correction, 'Corrigé');
    expect((await sync.pendingChanges()).total, 0);

    // Un autre administrateur, sans la partie réservée, ne peut pas la vider.
    server.premium = false;
    await device('admin2');
    await sync.pull(isAdmin: true);
    final db = await AppDatabase.instance.database;
    await db.update('past_papers', {'title': 'Changée'},
        where: 'title = ?', whereArgs: ['Réservée']);
    final changes = await sync.pendingChanges();
    expect([changes.total, changes.heldBack], [0, 1]);

    await device('candidat');
    await sync.pull(isAdmin: false);
    expect((await paper()).statement, 'Énoncé');
    expect((await paper()).correction, isEmpty);
    expect((await paper()).premiumLocked, isTrue);
    expect((await exam()).statement, isEmpty);

    // Abonné ensuite, sans nouvelle publication.
    server.premium = true;
    await sync.pull(isAdmin: false);
    expect((await paper()).correction, 'Corrigé');
    expect((await paper()).premiumLocked, isFalse);
    expect((await exam()).statement, 'Sujet');
    expect((await exam()).correction, 'Solution');
  });

  test('cours, fiches et questions Premium : titre pour tous, texte réservé',
      () async {
    PremiumAccess.role = UserRole.admin;
    addTearDown(() => PremiumAccess.role = UserRole.candidat);
    final start = await PremiumContents().counts();
    expect(start.values.every((count) => count.premium == 0), isTrue);
    await saveQuestion('Question payante');
    final course = await knowledge.add(const KnowledgeEntry(
        rubrique: 'Essai', title: 'Cours payant', content: 'Le texte'));
    await quiz.saveFlashcard(
        categoryId: 1,
        cycleRestrict: 'TOUS',
        title: 'Fiche payante',
        content: 'Le mémo',
        isPremium: true);
    final contents = PremiumContents();
    await contents.setPremium(PremiumKind.courses, [course], premium: true);
    await contents.setPremium(
        PremiumKind.questions, [await idOf('Question payante')],
        premium: true);
    // Corriger une question ne change pas son réglage.
    await saveQuestion('Question payante', id: await idOf('Question payante'));
    final counts = await contents.counts();
    for (final kind in [
      PremiumKind.courses,
      PremiumKind.questions,
      PremiumKind.flashcards
    ]) {
      expect(counts[kind]!.premium, 1, reason: kind.label);
      expect(counts[kind]!.free, start[kind]!.free, reason: kind.label);
    }
    server.premium = true;
    await sync.publish();
    await sync.pull(isAdmin: true);
    expect((await sync.pendingChanges()).total, 0);

    Future<KnowledgeEntry> readCourse() async =>
        (await knowledge.search()).firstWhere((e) => e.title == 'Cours payant');
    Future<String> readCard() async =>
        (await quiz.flashcardsForCycle(Cycle.officier))
            .firstWhere((card) => card.title == 'Fiche payante')
            .content;
    Future<List<String>> readQuestions() async => [
          for (final q
              in await quiz.questionsForCategory(1, concoursType: 'PRO'))
            q.text,
        ];
    Future<void> expectClosed() async {
      expect((await readCourse()).closed, isTrue);
      expect((await readCourse()).content, isEmpty);
      expect(await readCard(), isEmpty);
      expect(await readQuestions(), isNot(contains('Question payante')));
      expect(await quiz.closedQuestionCounts(), {1: 1});
    }

    await device('candidat');
    PremiumAccess.role = UserRole.candidat;
    server.premium = false;
    await sync.pull(isAdmin: false);
    await expectClosed();

    // Abonné : le serveur envoie tout, les réponses comprises.
    server.premium = true;
    await sync.pull(isAdmin: false);
    // Sans abonnement en cours, ce qui est déjà sur l'appareil reste fermé.
    await expectClosed();
    PremiumAccess.role = UserRole.admin;
    expect((await readCourse()).content, 'Le texte');
    expect(await readCard(), 'Le mémo');
    expect(await readQuestions(), contains('Question payante'));
    expect(await quiz.closedQuestionCounts(), isEmpty);
    final question = (await quiz.adminQuestionsForCategory(1))
        .firstWhere((q) => q.text == 'Question payante');
    expect(question.options.map((o) => (o.text, o.isCorrect)),
        [('Oui', true), ('Non', false)]);
  }, skip: kPublicTest);

  test('un appareil déjà installé reçoit les fiches, sans rien renvoyer',
      () async {
    await sync.pull(isAdmin: false);
    final db = await AppDatabase.instance.database;
    // L'état laissé par la version précédente.
    await db.delete('app_settings',
        where: 'key = ?', whereArgs: ['content_sync_baseline_fiches']);
    await db.update('flashcards', {'title': 'Corrigée ici'},
        where: 'id = ?', whereArgs: [1]);
    expect((await sync.pendingChanges()).total, 1);
    await sync.publish();
    expect(server.contents.values.single.kind, 'flashcard');
  });

  test('une installation neuve n\'a rien à envoyer', () async {
    expect((await sync.pendingChanges()).total, 0);
  });

  test('ajout, correction et retrait arrivent chez les candidats', () async {
    final bundled = (await questions()).first;
    await saveQuestion('Question partagée ?');
    await saveQuestion('Brouillon ?', isDraft: true);
    await saveQuestion('Question livrée corrigée ?', id: await idOf(bundled));
    await knowledge.add(const KnowledgeEntry(
        rubrique: 'Droit pénal', title: 'Fiche', content: 'Texte'));
    final changes = await sync.pendingChanges();
    expect([changes.added, changes.modified, changes.removed], [2, 1, 0]);
    await sync.publish();
    expect((await sync.pendingChanges()).total, 0);

    await device('candidat');
    final before = (await questions()).length;
    await sync.pull(isAdmin: false);
    var texts = await questions();
    expect(texts, hasLength(before + 1));
    expect(texts, contains('Question partagée ?'));
    expect(texts, contains('Question livrée corrigée ?'));
    expect(texts, isNot(contains(bundled)));
    expect(texts, isNot(contains('Brouillon ?')));
    final received = (await quiz.adminQuestionsForCategory(1))
        .firstWhere((q) => q.text == 'Question partagée ?');
    expect([for (final o in received.options) (o.text, o.isCorrect)],
        [('Oui', true), ('Non', false)]);
    final db = await AppDatabase.instance.database;
    expect(
        await db.query('knowledge_entries',
            where: 'title = ?', whereArgs: ['Fiche']),
        hasLength(1));

    await device('admin');
    await quiz.deleteQuestion(await idOf('Question partagée ?'));
    await sync.publish();
    await device('candidat');
    await sync.pull(isAdmin: false);
    texts = await questions();
    expect(texts, hasLength(before));
    expect(texts, isNot(contains('Question partagée ?')));
  });

  test('hors ligne, rien n\'est perdu et l\'envoi peut être repris', () async {
    await saveQuestion('Question ?');
    server.online = false;
    await expectLater(sync.publish(), throwsA(isA<AccountException>()));
    await sync.pull(isAdmin: true);
    expect((await sync.pendingChanges()).added, 1);
    expect(await questions(), contains('Question ?'));

    server
      ..online = true
      ..loseAnswer = true;
    await expectLater(sync.publish(), throwsA(isA<AccountException>()));
    server.loseAnswer = false;
    await sync.publish();
    expect(server.contents, hasLength(1));
  });

  test('un second administrateur ne perd pas ses changements', () async {
    await saveQuestion('Commune ?');
    await sync.publish();
    await device('admin2');
    await sync.pull(isAdmin: true);
    await saveQuestion('Version 2 ?', id: await idOf('Commune ?'));

    await device('admin');
    await saveQuestion('Version 1 ?', id: await idOf('Commune ?'));
    await saveQuestion('Autre ?');
    await sync.publish();

    await device('admin2');
    await sync.pull(isAdmin: true);
    final texts = await questions();
    expect(texts, containsAll(['Version 2 ?', 'Autre ?']));
    expect((await sync.pendingChanges()).modified, 1);
    await sync.publish();
    expect(server.contents.values.map((c) => c.payload['question_text']),
        contains('Version 2 ?'));
  });

  test('plus d\'une page de contenus est reçue en entier', () async {
    for (var i = 0; i < 120; i++) {
      await saveQuestion('Question $i ?');
    }
    await sync.publish();
    await device('candidat');
    final before = (await questions()).length;
    await sync.pull(isAdmin: false);
    expect(await questions(), hasLength(before + 120));
  });

  test('un contenu inconnu ou abîmé ne bloque pas les suivants', () async {
    await server.publishContents(const [
      SharedContent(key: 'a', kind: 'nouveau', payload: {'x': 1}),
      SharedContent(key: 'b', kind: 'question', payload: {'category_id': 1}),
      SharedContent(key: 'c', kind: 'knowledge', payload: {
        'rubrique': 'Droit',
        'title': 'Valable',
        'content': 'Texte',
      }),
    ]);
    await sync.pull(isAdmin: false);
    final db = await AppDatabase.instance.database;
    expect(
        await db.query('knowledge_entries',
            where: 'title = ?', whereArgs: ['Valable']),
        hasLength(1));
  });

  test('un fichier joint sans texte est signalé, pas envoyé', () async {
    await knowledge.add(const KnowledgeEntry(
        rubrique: 'Droit', title: 'PDF', content: '', filePath: '/x.pdf'));
    final changes = await sync.pendingChanges();
    expect([changes.total, changes.heldBack], [0, 1]);
  });

  testWidgets('l\'envoi demande une confirmation', (tester) async {
    // La base répond hors du temps simulé par le test.
    Future<void> waitFor(String text) async {
      for (var i = 0; i < 300 && find.text(text).evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 5));
      }
      expect(find.text(text), findsOneWidget);
    }

    await tester.runAsync(() => saveQuestion('Question ?'));
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ContentPublishCard())));
    await waitFor('À envoyer : 1 ajout');
    await tester.tap(find.text('Envoyer aux candidats'));
    await tester.pumpAndSettle();
    expect(server.contents, isEmpty);
    await tester.tap(find.text('Envoyer'));
    await waitFor('Les candidats ont vos derniers contenus.');
    expect(server.contents, hasLength(1));
    await waitFor('Contenus envoyés aux candidats.');
  });
}
