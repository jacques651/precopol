import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/library_service.dart';
import 'package:police_concours_bf/data/premium_access.dart';
import 'package:police_concours_bf/data/repositories/premium_repository.dart';
import 'package:police_concours_bf/data/repositories/quiz_repository.dart';
import 'package:police_concours_bf/models/admin_question.dart';
import 'package:police_concours_bf/models/tariff.dart';
import 'package:police_concours_bf/models/trainer_terms.dart';
import 'package:police_concours_bf/screens/flashcards_admin_screen.dart';
import 'package:police_concours_bf/screens/my_questions_screen.dart';
import 'package:police_concours_bf/screens/trainer_terms_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/widgets/admin_questions.dart';
import 'package:police_concours_bf/widgets/premium_contents_admin.dart';
import 'package:police_concours_bf/widgets/premium_space.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Library extends Fake implements LibraryService {}

class _Server extends Fake implements AccountService {
  @override
  final LibraryService library = _Library();

  @override
  Future<List<Map<String, dynamic>>> premiumPlans() async =>
      throw const AccountException('Hors ligne', offline: true);

  final questions = <AdminQuestion>[
    AdminQuestion(
        id: 'q1',
        userName: 'Awa',
        title: 'Garde à vue',
        question: 'Quelle est la durée ?',
        askedAt: DateTime(2027)),
  ];
  TrainerTerms terms = const TrainerTerms();

  @override
  Future<List<AdminQuestion>> adminQuestions() async => [...questions];

  @override
  Future<List<AdminQuestion>> myAdminQuestions() async => [...questions];

  @override
  Future<void> answerAdminQuestion(String id, String answer) async {
    final old = questions.removeAt(0);
    questions.add(AdminQuestion(
        id: old.id,
        userName: old.userName,
        title: old.title,
        question: old.question,
        askedAt: old.askedAt,
        answer: answer,
        answeredAt: DateTime(2027)));
  }

  @override
  Future<TrainerTerms> myTrainerTerms() async => terms;

  @override
  Future<void> saveTrainerTerms(TrainerTerms value) async => terms = value;

  List<Tariff> prices = const [];

  @override
  Future<void> saveTrainerPrices(List<Tariff> value) async => prices = value;
}

PremiumContent _content({required bool open}) => PremiumContent(
      open: open,
      status: PremiumStatus(activeUntil: open ? DateTime(2027, 3) : null),
      plans: const [
        PremiumPlan(id: 'm', name: 'Mensuel', durationDays: 30, price: 2000),
      ],
      counts: const {
        PremiumKind.courses: (free: 3, premium: 4),
        PremiumKind.pastPapers: (free: 0, premium: 2),
      },
      files: 1,
      items: [
        (
          kind: 'Cours',
          title: 'La garde à vue',
          icon: Icons.menu_book_outlined,
          builder: (_) => const Text('Contenu réservé'),
        ),
      ],
      answers: 0,
    );

void main() {
  late _Server server;

  setUp(() => AccountService.instance = server = _Server());
  tearDown(() => AccountService.instance = null);

  Future<void> show(WidgetTester tester, Widget child,
      {Size size = const Size(1366, 900)}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: MaterialApp(home: child),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Widget space({required bool open}) => Scaffold(
        body: SingleChildScrollView(
          child: PremiumSpace(load: (_) async => _content(open: open)),
        ),
      );

  testWidgets('sans abonnement, l\'espace Premium montre sans ouvrir',
      (tester) async {
    for (final size in const [Size(1366, 900), Size(360, 1800)]) {
      await show(tester, space(open: false), size: size);
      expect(find.text('4 textes'), findsOneWidget);
      expect(find.text('2 corrigés'), findsOneWidget);
      expect(find.text('Bientôt'), findsOneWidget);
      expect(find.text('Demander le Premium'), findsOneWidget);
      expect(find.text('Poser une question'), findsNothing);
      expect(find.byIcon(Icons.lock_outline), findsNWidgets(6));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('avec l\'abonnement, tout est ouvert', (tester) async {
    await show(tester, space(open: true));
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.text('Premium actif jusqu\'au 1er mars 2027'), findsOneWidget);
    expect(find.text('Demander le Premium'), findsNothing);
    await tester.tap(find.text('La garde à vue'));
    await tester.pumpAndSettle();
    expect(find.text('Contenu réservé'), findsOneWidget);
  });

  testWidgets('l\'administrateur répond à une question', (tester) async {
    int? waiting;
    await show(tester,
        Scaffold(body: AdminQuestions(onWaiting: (count) => waiting = count)),
        size: const Size(360, 900));
    expect(waiting, 1);
    await tester.tap(find.text('Répondre'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Lisez le cours.');
    await tester.tap(find.text('Envoyer la réponse'));
    await tester.pumpAndSettle();
    expect(waiting, 0);
    expect(find.text('Votre réponse : Lisez le cours.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le formateur écrit ses conditions et ses moyens de paiement',
      (tester) async {
    await show(tester, const TrainerTermsScreen(), size: const Size(360, 1900));
    await tester.tap(find.text('Nouveau tarif'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semaine'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Prix en francs CFA'), '1500');
    await tester.tap(find.text('Créer'));
    await tester.pumpAndSettle();
    expect((server.prices.single.days, server.prices.single.price), (7, 1500));
    expect(find.text('${francs(1500)} par semaine'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.text('Vos tarifs')))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Être présent.');
    await tester.enterText(find.byType(TextField).at(1), 'Orange Money');
    await tester.enterText(find.byType(TextField).at(2), '70 00 00 00');
    await tester.tap(find.text('Ajouter un moyen'));
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(server.terms.conditions, 'Être présent.');
    // Une ligne laissée vide n'empêche pas d'enregistrer.
    expect(server.terms.methods.single.number, '70 00 00 00');
    expect(tester.takeException(), isNull);
  });

  group('avec la base', () {
    late Directory root;
    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      root = await Directory.systemTemp.createTemp('preco_espace_');
      await databaseFactory.setDatabasesPath(root.path);
    });
    tearDown(() async {
      await AppDatabase.instance.close();
      await root.delete(recursive: true);
    });

    test('chaque type de contenu se liste', () async {
      for (final kind in PremiumKind.values) {
        final titles = await PremiumContents().titles(kind);
        final count = (await PremiumContents().counts())[kind]!;
        expect(titles.length, count.free + count.premium, reason: kind.label);
      }
    });

    testWidgets('l\'administrateur réserve une fiche', (tester) async {
      AccountService.instance = null;
      await tester.runAsync(() => QuizRepository().saveFlashcard(
          categoryId: 1,
          cycleRestrict: 'TOUS',
          title: 'Fiche à réserver',
          content: 'Texte'));
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump();
        }
      }

      await show(tester, const Scaffold(body: PremiumContentsAdmin()));
      await tester.tap(find.text('Fiches'));
      await settle();
      await tester.enterText(find.byType(TextField), 'à réserver');
      await settle();
      expect(find.text('Fiche à réserver'), findsOneWidget);
      await tester.tap(find.text('Premium'));
      await settle();
      final card = (await tester.runAsync(
              () => PremiumContents().titles(PremiumKind.flashcards)))!
          .singleWhere((item) => item.title == 'Fiche à réserver');
      expect(card.premium, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('l\'administrateur crée, corrige et supprime une fiche',
        (tester) async {
      AccountService.instance = null;
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await settle();
      }

      await show(tester, const FlashcardsAdminScreen());
      await settle();
      await tap(find.text('Ajouter'));
      // Une fiche vide n'est pas enregistrée.
      await tap(find.text('Enregistrer'));
      expect(find.text('Écrivez un titre et un texte.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Fiche neuve');
      await tester.enterText(find.byType(TextField).at(1), 'Son texte');
      await tap(find.text('Enregistrer'));
      expect(find.text('Fiche neuve'), findsOneWidget);

      await tap(find.text('Fiche neuve'));
      await tester.enterText(find.byType(TextField).at(0), 'Fiche corrigée');
      await tap(find.text('Enregistrer'));
      expect(find.text('Fiche neuve'), findsNothing);
      final row = find.ancestor(
          of: find.text('Fiche corrigée'), matching: find.byType(ListTile));
      final bin =
          find.descendant(of: row, matching: find.byIcon(Icons.delete_outline));

      await tap(bin);
      await tap(find.text('Annuler'));
      expect(find.text('Fiche corrigée'), findsOneWidget);
      await tap(bin);
      await tap(find.text('Supprimer'));
      expect(find.text('Fiche corrigée'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sans abonnement, poser une question mène aux offres',
        (tester) async {
      await tester.runAsync(() async {
        await show(tester, const MyQuestionsScreen());
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      expect(find.text('Voir les offres'), findsOneWidget);
      expect(find.text('Poser une question'), findsNothing);
      // La question déjà posée, et sa réponse, restent lisibles.
      expect(find.text('Garde à vue'), findsOneWidget);
    });
  });
}
