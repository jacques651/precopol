import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/content_sync.dart';
import 'package:police_concours_bf/data/repositories/learning_repository.dart';
import 'package:police_concours_bf/models/ad.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/exam.dart';
import 'package:police_concours_bf/models/shared_content.dart';
import 'package:police_concours_bf/screens/ads_screen.dart';
import 'package:police_concours_bf/screens/exam_result_screen.dart';
import 'package:police_concours_bf/widgets/ads_card.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// La base du serveur ne garde pas l'ordre des champs.
Object? _reordered(Object? value) => switch (value) {
      Map() => {
          for (final entry in value.entries.toList().reversed)
            entry.key as String: _reordered(entry.value),
        },
      List() => [for (final item in value) _reordered(item)],
      _ => value,
    };

class _Server extends Fake implements AccountService {
  final contents = <String, SharedContent>{};
  var version = 0;
  var online = true;
  final ads = <Ad>[];
  final reviews = <String>[];

  @override
  Future<List<SharedContent>> contentsAfter(int after,
          {required int limit}) async =>
      contents.values.where((c) => c.version > after).toList()
        ..sort((a, b) => a.version.compareTo(b.version));

  @override
  Future<void> publishContents(List<SharedContent> items) async {
    for (final item in items) {
      contents[item.key] = SharedContent.fromMap({
        ...item.toMap(),
        'payload': _reordered(item.payload),
        'version': ++version,
      });
    }
  }

  @override
  Future<Map<String, Map<String, Object?>>> premiumContents(
          List<String> keys) async =>
      const {};

  @override
  Future<List<Ad>> publishedAds({required int limit}) async {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    return ads;
  }

  @override
  Future<List<Ad>> managedAds({required bool mine}) async => ads;

  @override
  Future<void> reviewAd(String id, {required bool approved}) async =>
      reviews.add('$id $approved');
}

void main() {
  late _Server server;

  setUp(() => AccountService.instance = server = _Server());
  tearDown(() => AccountService.instance = null);

  group('programmes', () {
    late Directory root;
    final repo = LearningRepository();
    final sync = ContentSync.instance;
    const pro = ConcoursType.professionnel;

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
      root = await Directory.systemTemp.createTemp('preco_programmes_');
      await device('admin');
    });
    tearDown(() async {
      await AppDatabase.instance.close();
      await root.delete(recursive: true);
    });

    Future<List<String>> names() async => [
          for (final subject in await repo.forCandidate(pro, Cycle.officier))
            subject.name,
        ];

    test('publié, corrigé puis supprimé chez les candidats', () async {
      final program = await repo.ensureProgram(pro, Cycle.officier);
      // Encore vide : rien à envoyer.
      expect((await sync.pendingChanges()).total, 0);
      final subject = await repo.addSubject(program, 'Zoologie');
      await repo.addSubject(program, 'Droit');
      final module = await repo.addModule(subject, 'Module 1');
      await repo.addChapter(module, 'Chapitre 1');
      expect((await sync.pendingChanges()).added, 1);
      await sync.publish();
      expect((await sync.pendingChanges()).total, 0);
      await sync.pull(isAdmin: true);
      expect((await sync.pendingChanges()).total, 0);

      await device('candidat');
      await sync.pull(isAdmin: false);
      // Dans l'ordre d'ajout.
      expect(await names(), ['Zoologie', 'Droit']);
      final received = await repo.forCandidate(pro, Cycle.officier);
      expect(received.first.children.single.children.single.name, 'Chapitre 1');
      expect(await repo.forCandidate(pro, Cycle.commissaire), isEmpty);

      await device('admin');
      await repo.rename('learning_subjects', subject, 'Histoire');
      expect((await sync.pendingChanges()).modified, 1);
      await sync.publish();
      await device('candidat');
      await sync.pull(isAdmin: false);
      expect(await names(), ['Histoire', 'Droit']);

      await device('admin');
      await repo.delete('learning_programs', program);
      expect((await sync.pendingChanges()).removed, 1);
      await sync.publish();
      await device('candidat');
      await sync.pull(isAdmin: false);
      expect(await names(), isEmpty);
    });

    test('un changement non envoyé de l\'administrateur est gardé', () async {
      final program = await repo.ensureProgram(pro, Cycle.officier);
      await repo.addSubject(program, 'Droit');
      await sync.publish();
      await device('admin2');
      final other = await repo.ensureProgram(pro, Cycle.officier);
      await repo.addSubject(other, 'Autre');
      await sync.pull(isAdmin: true);
      expect(await names(), ['Autre']);
    });
  });

  group('annonces', () {
    const ad = Ad(
        id: 'a',
        title: 'Rentrée',
        author: 'Centre',
        link: 'https://centre.test',
        status: 'PENDING');

    testWidgets('l\'accueil les montre, et reste vide hors ligne',
        (tester) async {
      server.ads.add(ad);
      await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: AdsCard(key: Key('1')))));
      await tester.pumpAndSettle();
      expect(find.text('Rentrée'), findsOneWidget);
      expect(find.text('En savoir plus'), findsOneWidget);
      server.online = false;
      await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: AdsCard(key: Key('2')))));
      await tester.pumpAndSettle();
      expect(find.text('Annonces'), findsNothing);
    });

    testWidgets('l\'administrateur valide', (tester) async {
      server.ads.add(ad);
      await tester.pumpWidget(const MaterialApp(home: AdsScreen(review: true)));
      await tester.pumpAndSettle();
      expect(find.text('À valider'), findsOneWidget);
      await tester.tap(find.text('Valider'));
      await tester.pumpAndSettle();
      expect(server.reviews, ['a true']);
    });

    test('seuls les liens web sont acceptés', () {
      expect(isWebLink('https://centre.test/a'), isTrue);
      expect(isWebLink('javascript:alert(1)'), isFalse);
      expect(isWebLink('centre.test'), isFalse);
    });
  });

  group('note éliminatoire', () {
    ExamSession session(double first, double second) => ExamSession(
          id: 's',
          userId: 'u',
          cycle: 'OFFICIER',
          startedAt: DateTime(2027),
          results: [
            for (final (id, score) in [first, second].indexed)
              ExamResult(
                  id: '$id',
                  sessionId: 's',
                  subjectId: id,
                  subjectTitle: 'Épreuve $id',
                  score: score,
                  coefficient: 1),
          ],
        );

    test('moins de 7 élimine, même avec une bonne moyenne', () {
      expect(session(6.99, 20).isEliminated, isTrue);
      expect(session(7, 20).isEliminated, isFalse);
      expect(session(7, 20).mention, 'Admissible');
      expect(session(9, 9).mention, 'Non admissible');
    });

    testWidgets('le résultat le dit', (tester) async {
      await tester.pumpWidget(
          MaterialApp(home: ExamResultScreen(session: session(5, 20))));
      expect(find.textContaining('Recalé'), findsOneWidget);
      expect(find.text('Éliminatoire'), findsOneWidget);
    });
  });
}
