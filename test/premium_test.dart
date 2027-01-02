import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/features.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/premium_repository.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/past_paper.dart';
import 'package:police_concours_bf/screens/past_paper_detail_screen.dart';
import 'package:police_concours_bf/screens/payment_screen.dart';
import 'package:police_concours_bf/screens/premium_admin_screen.dart';
import 'package:police_concours_bf/screens/premium_screen.dart';
import 'package:police_concours_bf/models/trainer_terms.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Faux serveur. Les règles d'accès elles-mêmes sont testées dans `backend/`.
class _Server extends Fake implements AccountService {
  Account? account = Account.fromMap(const {
    'id': 'awa',
    'name': 'Awa',
    'cycle': 'OFFICIER',
    'concours_type': 'PRO',
    'role': 'CANDIDAT',
  });
  var online = true;
  final plans = <Map<String, dynamic>>[];
  final requests = <Map<String, dynamic>>[];

  var open = false;
  final payments = <Map<String, dynamic>>[];

  /// État que le prestataire donnera à la prochaine vérification.
  var outcome = 'PENDING';

  @override
  Future<bool> paymentsOpen() async {
    _connect();
    return open;
  }

  @override
  Future<void> savePaymentsOpen(bool value) async => open = value;

  Map<String, dynamic> info = const {};

  @override
  Future<Map<String, dynamic>> premiumPaymentInfo() async => info;

  @override
  Future<void> savePremiumPaymentInfo(PremiumPaymentInfo value) async =>
      info = {
        'instructions': value.instructions,
        'payment_methods': [for (final m in value.methods) m.toMap()],
      };

  @override
  Future<void> setPremiumReference(String reference) async =>
      requests.last['payment_reference'] = reference;

  @override
  Future<PaymentPage> startPayment(String planId) async {
    _connect();
    if (!requests.any((row) => row['status'] == 'PENDING')) {
      await requestPremium(planId);
    }
    final id = 'pay${payments.length}';
    payments.add({
      'id': id,
      'user_name': 'Awa',
      'plan_name': 'Mensuel',
      'amount': 2000,
      'status': 'PENDING',
      'test': true,
      'created_at': '2026-12-31T10:00:00Z',
    });
    return (id: id, url: Uri.parse('https://pay.test/1'), amount: 2000);
  }

  @override
  Future<void> checkPayments() async {
    _connect();
    payments.last['status'] = outcome;
    if (outcome == 'PAID') {
      await reviewPremium(requests.last['id'] as String, approved: true);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> premiumPayments(
      {required bool mine}) async {
    _connect();
    return payments;
  }

  void _connect() {
    if (!online) throw const AccountException('Hors ligne', offline: true);
  }

  @override
  Future<Account?> cached() async => account;

  @override
  Future<List<Map<String, dynamic>>> premiumPlans() async {
    _connect();
    return plans;
  }

  @override
  Future<List<Map<String, dynamic>>> myPremium() async {
    _connect();
    return requests;
  }

  @override
  Future<List<Map<String, dynamic>>> pendingPremiumRequests() async {
    _connect();
    return requests.where((row) => row['status'] == 'PENDING').toList();
  }

  @override
  Future<void> createPremiumPlan(
      {required String name,
      required int durationDays,
      required double price,
      String? benefits}) async {
    _connect();
    plans.add({
      'id': 'p${plans.length}',
      'name': name,
      'duration_days': durationDays,
      'price': price,
      'benefits': benefits,
      'active': true,
      'created_at': '2026-12-31T00:00:00Z',
    });
  }

  @override
  Future<void> requestPremium(String planId) async {
    _connect();
    requests.add({
      'id': 'r${requests.length}',
      'user_id': 'awa',
      'user_name': 'Awa',
      'plan_id': planId,
      'plan_name': 'Mensuel',
      'status': 'PENDING',
      'requested_at': '2026-12-31T00:00:00Z',
    });
  }

  @override
  Future<void> reviewPremium(String id, {required bool approved}) async {
    _connect();
    requests.firstWhere((row) => row['id'] == id).addAll({
      'status': approved ? 'ACTIVE' : 'REFUSED',
      if (approved)
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(days: 30))
            .toIso8601String(),
    });
  }
}

void main() {
  late Directory root;
  final repo = PremiumRepository();

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('preco_premium_');
    await databaseFactory.setDatabasesPath(root.path);
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  test('avec serveur : demande, validation, puis lecture hors ligne', () async {
    final server = _Server();
    AccountService.instance = server;
    await repo.createPlan(name: 'Mensuel', durationDays: 30, price: 2000);
    final plan = (await repo.plans()).single;
    await repo.request(userId: 'awa', planId: plan.id);
    expect((await repo.statusFor('awa')).pending, isTrue);
    expect((await repo.statusFor('awa')).isActive, isFalse);
    await repo.review(
        id: (await repo.pendingRequests()).single.id, approved: true);
    await repo.refresh();
    server.online = false;
    await expectLater(repo.refresh(), throwsA(isA<AccountException>()));
    expect((await repo.statusFor('awa')).isActive, isTrue);
    expect((await repo.statusFor('issa')).isActive, isFalse);
  });

  test('sans serveur : un renouvellement prolonge la période', () async {
    final state = AppState();
    await state.load();
    await state.setProfile(Cycle.officier, ConcoursType.professionnel);
    final user = state.user!.id;
    await repo.createPlan(name: 'Mensuel', durationDays: 30, price: 2000);
    final plan = (await repo.plans()).single;
    for (var i = 0; i < 2; i++) {
      await repo.request(userId: user, planId: plan.id);
      await repo.review(
          id: (await repo.pendingRequests()).single.id, approved: true);
    }
    final until = (await repo.statusFor(user)).activeUntil!;
    expect(until.difference(DateTime.now()).inDays, inInclusiveRange(59, 60));
    await repo.setPlanActive(plan.id, active: false);
    expect(await repo.plans(), isEmpty);
    expect((await repo.statusFor(user)).isActive, isTrue);
  });

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final state = AppState();
    await tester.runAsync(() async {
      await state.load();
      if (state.account != null) await state.useAccount(state.account!);
    });
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: state, child: MaterialApp(home: screen)));
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(finder, findsWidgets);
  }

  testWidgets('un prix illisible ne crée pas une offre gratuite',
      (tester) async {
    final server = _Server();
    AccountService.instance = server;
    await show(tester, const PremiumAdminScreen());
    await waitFor(tester, find.text('Aucune offre.'));
    await tester.tap(find.text('Nouvelle offre'));
    await waitFor(tester, find.text('Créer'));
    await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'Mensuel');
    await tester.enterText(
        find.widgetWithText(TextField, 'Prix en FCFA'), '2.000');
    await tester.tap(find.text('Créer'));
    await tester.pump();
    expect(find.textContaining('un prix en francs'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Prix en FCFA'), '2 000');
    await tester.tap(find.text('Créer'));
    await waitFor(tester, find.textContaining('2000 F'));
    expect(server.plans.single['price'], 2000);
  });

  testWidgets('le candidat demande une offre une seule fois', (tester) async {
    final server = _Server();
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);
    await show(tester, const PremiumScreen());
    await waitFor(tester, find.text('2000 F'));
    await tester.tap(find.text('2000 F'));
    await waitFor(tester, find.textContaining('en attente de validation'));
    await tester.tap(find.text('2000 F'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(server.requests, hasLength(1));
  });

  testWidgets('sans paiement en ligne : numéro affiché, référence, validation',
      (tester) async {
    final server = _Server();
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);

    await show(tester, const PremiumAdminScreen());
    await waitFor(tester, find.textContaining('Aucun numéro'));
    expect(find.text('Orange Money et Moov Money'), findsNothing);
    await tester.tap(find.text('Modifier'));
    await waitFor(tester, find.text('Enregistrer'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Numéro'), '70 00 00 00');
    await tester.tap(find.text('Enregistrer'));
    await waitFor(tester, find.text('Orange Money · 70 00 00 00'));

    await show(tester, const PremiumScreen());
    await waitFor(tester, find.text('Orange Money · 70 00 00 00'));
    expect(find.text('Envoyer la référence'), findsNothing);
    await tester.tap(find.text('2000 F'));
    await waitFor(tester, find.text('Envoyer la référence'));
    await tester.enterText(find.byType(TextField), 'MP123');
    await tester.tap(find.text('Envoyer la référence'));
    await waitFor(tester, find.textContaining('Référence envoyée'));
    expect(server.requests.single['payment_reference'], 'MP123');

    await show(tester, const PremiumAdminScreen());
    await waitFor(tester, find.textContaining('Référence MP123'));
    await tester.tap(find.byTooltip('Activer'));
    await waitFor(tester, find.textContaining('Référence notée : MP123'));
    await tester.tap(find.text('Activer'));
    await waitFor(tester, find.text('Aucune demande.'));
    expect(server.requests.single['status'], 'ACTIVE');
  }, skip: kOnlinePayment);

  testWidgets('le paiement en ligne active le Premium après vérification',
      (tester) async {
    final server = _Server()..open = true;
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);
    final opened = <Uri>[];
    await show(
        tester,
        PaymentScreen(
            plan: const PremiumPlan(
                id: 'p0', name: 'Mensuel', durationDays: 30, price: 2000),
            open: (url) async {
              opened.add(url);
              return true;
            }));
    await waitFor(tester, find.text('Ouvrir la page de paiement'));
    expect(find.textContaining('aucun argent réel'), findsOneWidget);
    expect(find.textContaining('vérifier'), findsNothing);
    await tester.tap(find.text('Ouvrir la page de paiement'));
    await waitFor(tester, find.text('J\'ai payé, vérifier'));
    expect(opened.single.host, 'pay.test');

    await tester.tap(find.text('J\'ai payé, vérifier'));
    await waitFor(tester, find.textContaining('pas encore reçu'));
    expect(find.textContaining('est actif'), findsNothing);

    // Le retour dans l'application vérifie tout seul.
    server.outcome = 'PAID';
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitFor(tester, find.text('Paiement reçu. Votre Premium est actif.'));
    final status =
        await tester.runAsync(() => PremiumRepository().statusFor('awa'));
    expect(status!.isActive, isTrue);
  });

  testWidgets('un paiement annulé n\'active rien et peut être repris',
      (tester) async {
    final server = _Server()
      ..open = true
      ..outcome = 'FAILED';
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);
    await show(
        tester,
        PaymentScreen(
            plan: const PremiumPlan(
                id: 'p0', name: 'Mensuel', durationDays: 30, price: 2000),
            open: (_) async => true));
    await waitFor(tester, find.text('Ouvrir la page de paiement'));
    await tester.tap(find.text('Ouvrir la page de paiement'));
    await waitFor(tester, find.text('J\'ai payé, vérifier'));
    await tester.tap(find.text('J\'ai payé, vérifier'));
    await waitFor(tester, find.textContaining('annulé ou refusé'));
    expect(server.requests.single['status'], 'PENDING');
    await tester.tap(find.text('Réessayer'));
    await waitFor(tester, find.text('Ouvrir la page de paiement'));
    expect(server.payments, hasLength(2));
  });

  testWidgets('le candidat choisit entre payer et voir l\'administrateur',
      (tester) async {
    final server = _Server()..open = true;
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);
    // Paiement laissé en cours, terminé entre-temps chez le prestataire.
    await server.startPayment('p0');
    server.outcome = 'PAID';
    await show(tester, const PremiumScreen());
    await waitFor(tester, find.textContaining('Premium actif jusqu'));
    await tester.tap(find.text('2000 F'));
    await waitFor(tester, find.text('Payer en ligne'));
    await tester.tap(find.text('Voir l\'administrateur'));
    await waitFor(tester, find.textContaining('Votre demande est en attente'));
    expect(server.requests, hasLength(2));
  }, skip: !kOnlinePayment);

  testWidgets('l\'administrateur ouvre le paiement et voit les essais',
      (tester) async {
    final server = _Server();
    AccountService.instance = server;
    await server.startPayment('p0');
    await show(tester, const PremiumAdminScreen());
    await waitFor(tester, find.text('Orange Money et Moov Money'));
    expect(find.text('Mensuel · 2000 F · 31/12/2026 · En cours · Essai'),
        findsOneWidget);
    await tester.tap(find.text('Orange Money et Moov Money'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    expect(server.open, isTrue);
  }, skip: !kOnlinePayment);

  testWidgets('un corrigé réservé s\'ouvre avec l\'abonnement', (tester) async {
    const paper = PastPaper(
        id: 1,
        year: 2024,
        title: 'Annale',
        cycleRestrict: 'TOUS',
        statement: 'Énoncé libre',
        correction: 'Texte du corrigé',
        isPremium: true);
    final server = _Server();
    AccountService.instance = server;
    await server.createPremiumPlan(
        name: 'Mensuel', durationDays: 30, price: 2000);
    await show(tester, const PastPaperDetailScreen(paper: paper));
    await waitFor(tester, find.text('Voir les offres'));
    expect(find.text('Énoncé libre'), findsOneWidget);
    expect(find.text('Texte du corrigé'), findsNothing);

    await server.requestPremium('p0');
    await server.reviewPremium('r0', approved: true);
    await tester.pumpWidget(const SizedBox());
    await show(tester, const PastPaperDetailScreen(paper: paper));
    await waitFor(tester, find.text('Texte du corrigé'));
    expect(find.text('Voir les offres'), findsNothing);
  });
}
