import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/data/admin_overview.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/library_service.dart';
import 'package:police_concours_bf/models/ad.dart';
import 'package:police_concours_bf/models/admin_dashboard.dart';
import 'package:police_concours_bf/models/admin_question.dart';
import 'package:police_concours_bf/models/forum_post.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/screens/admin_dashboard.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/theme/app_theme.dart';
import 'package:police_concours_bf/widgets/dashboard_widgets.dart';
import 'package:police_concours_bf/widgets/exam_date.dart';
import 'package:police_concours_bf/widgets/menu_cards.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Library extends Fake implements LibraryService {
  @override
  Future<Never> load([Object? space]) async =>
      throw const AccountException('Hors ligne', offline: true);
}

/// Répond à tout, sauf à la médiathèque et aux chiffres.
class _Server extends Fake implements AccountService {
  static var waiting = 2;

  @override
  final LibraryService library = _Library();
  @override
  Future<List<TrainerRequest>> pendingTrainerRequests() async => const [];
  @override
  Future<List<Map<String, dynamic>>> pendingPremiumRequests() async => [
        for (var i = 0; i < waiting; i++) {'id': '$i'},
      ];
  @override
  Future<List<AdminQuestion>> adminQuestions() async => [
        for (final answer in const ['', 'Oui.'])
          AdminQuestion(
              id: answer,
              userName: 'Awa',
              title: 'Titre',
              question: 'Question',
              askedAt: DateTime(2027),
              answer: answer,
              answeredAt: answer.isEmpty ? null : DateTime(2027)),
      ];
  @override
  Future<List<Ad>> managedAds({required bool mine}) async => const [
        Ad(id: '1', title: 'Une', status: 'PENDING'),
        Ad(id: '2', title: 'Deux', status: 'PUBLISHED'),
      ];
  @override
  Future<List<ForumPost>> reportedForumPosts() async => const [];
  @override
  Future<AdminDashboard> adminDashboard() async =>
      throw const AccountException('Serveur à mettre à jour.');
  @override
  Future<List<Map<String, dynamic>>> premiumPlans() async => const [];
  @override
  Future<List<Map<String, dynamic>>> myPremium() async => const [];
  @override
  Future<Map<String, dynamic>> premiumPaymentInfo() async =>
      {'instructions': 'Par téléphone', 'payment_methods': const []};
}

class _AdminState extends AppState {
  @override
  bool get atEntrance => false;
  @override
  bool get loading => false;
  @override
  bool get isAdmin => true;
  @override
  bool get hasServer => true;
}

AdminDashboard _figures({int candidates = 1248}) => AdminDashboard.fromMap({
      'candidates': candidates,
      'candidates_week': candidates == 0 ? 0 : 34,
      'trainers': 12,
      'trainers_month': 0,
      'subscribers': 37,
      'subscribers_ending': 1,
      'revenue_month': 74000,
      'weeks': [
        for (var i = 0; i < 8; i++)
          {
            'start': DateTime.utc(2026, 11, 9 + 7 * i)
                .toIso8601String()
                .substring(0, 10),
            'signups': 6 + 4 * i,
            'revenue': 5000 * i,
          },
      ],
      'activity': [
        {
          'kind': 'question',
          'name': 'Mariam S.',
          'detail': 'Garde à vue',
          'at': '2026-12-31T10:05:00Z',
        },
      ],
    });

const _done = {
  SetupStep.plans: true,
  SetupStep.payment: false,
  SetupStep.premium: false,
  SetupStep.share: true,
};
const _noTask = {
  AdminTask.trainerRequests: 0,
  AdminTask.subscriptions: 0,
  AdminTask.questions: 0,
  AdminTask.proposals: 0,
  AdminTask.ads: 0,
  AdminTask.reports: 0,
};

Future<void> _show(WidgetTester tester, AdminOverview overview,
    {Size size = const Size(1366, 650), double text = 1}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  ShellNav.instance.syncRole(null);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.theme,
    home: AdminDashboardScreen(onLogout: () {}, load: () async => overview),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  late Directory root;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('tableau_');
    await databaseFactory.setDatabasesPath(root.path);
  });

  tearDown(() async {
    AccountService.instance = null;
    await AppDatabase.instance.close();
    await root.delete(recursive: true);
  });

  test('une lecture en panne n\'efface pas les autres', () async {
    final overview = await AdminOverview.load(_Server());
    expect(overview.tasks, {
      AdminTask.trainerRequests: 0,
      AdminTask.subscriptions: 2,
      AdminTask.questions: 1,
      AdminTask.ads: 1,
      AdminTask.reports: 0,
    });
    expect(overview.waiting, 4);
    expect(overview.figures, isNull);
    expect(overview.error, 'Serveur à mettre à jour.');
    expect(overview.setup[SetupStep.plans], isFalse);
    expect(overview.setup[SetupStep.payment], isTrue);
    expect(overview.setupKnown, isFalse);
  });

  // Avant les autres : ils laissent la base de l'application en cours
  // d'ouverture.
  testWidgets('une tâche ouvre la bonne page, et le retour relit les nombres',
      (tester) async {
    AccountService.instance = _Server();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 650);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => _AdminState(),
      child: const PoliceConcoursApp(),
    ));
    // La première ouverture remplit la base de l'application.
    Future<void> settle([Finder? until]) async {
      for (var i = 0; i < (until == null ? 10 : 150); i++) {
        if (until != null && until.evaluate().isNotEmpty) return;
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle(find.text('4 éléments à traiter'));
    expect(find.byType(MenuStrip), findsOneWidget);
    expect(find.text('4 éléments à traiter'), findsOneWidget);
    await tester.tap(find.text('Questions sans réponse'));
    await settle(find.text('Répondre'));
    expect(ShellNav.instance.tab, 2);
    expect(find.text('Répondre'), findsOneWidget);

    _Server.waiting = 1;
    addTearDown(() => _Server.waiting = 2);
    await ShellNav.instance.selectSection(0);
    await settle(find.text('3 éléments à traiter'));
    expect(find.text('3 éléments à traiter'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle();
  });

  testWidgets('les chiffres, la courbe et l\'activité', (tester) async {
    await _show(
        tester,
        AdminOverview(
            tasks: {..._noTask, AdminTask.ads: 3},
            figures: _figures(),
            setup: _done));
    expect(find.text('1\u00a0248'), findsOneWidget);
    expect(find.text('+ 34 cette semaine'), findsOneWidget);
    expect(find.text('74\u00a0000\u00a0F'), findsOneWidget);
    expect(find.text('1 se termine sous 7 jours'), findsOneWidget);
    expect(find.text('3 éléments à traiter'), findsOneWidget);
    expect(find.text('Nouvelle question de Mariam S.'), findsOneWidget);
    expect(find.text('9 nov.'), findsOneWidget);
    expect(find.text('7 déc.'), findsOneWidget);
    expect(
        find.byTooltip('Semaine du 9 novembre : 6 inscrits'), findsOneWidget);
    await tester.tap(find.text('Recettes'));
    await tester.pump();
    expect(find.byTooltip('Semaine du 16 novembre : 5\u00a0000 F CFA'),
        findsOneWidget);

    expect(find.text('Pour bien démarrer'), findsNothing);
    await tester.tap(find.text('Réglages à faire · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Pour bien démarrer'), findsOneWidget);
  });

  testWidgets('au départ, les réglages remplacent la courbe', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await _show(
        tester,
        AdminOverview(
            tasks: _noTask,
            figures: _figures(candidates: 0),
            setup: {..._done, SetupStep.share: false}));
    expect(find.text('Évolution'), findsNothing);
    expect(find.text('1 sur 4'), findsOneWidget);
    expect(find.text('Rien à traiter'), findsOneWidget);
    await tester.tap(find.text('Copier'));
    await tester.pump();
    expect(copied, startsWith('https://'));
  });

  testWidgets('sans les chiffres du serveur, les demandes restent visibles',
      (tester) async {
    await _show(
        tester,
        const AdminOverview(
            tasks: {AdminTask.subscriptions: 1}, error: 'À mettre à jour.'));
    expect(find.text('À mettre à jour.'), findsOneWidget);
    expect(find.text('1 élément à traiter'), findsOneWidget);
    expect(find.text('Pas encore disponible'), findsNWidgets(4));
    await _show(tester, const AdminOverview());
    expect(find.text('Rien à traiter'), findsNothing);
  });

  testWidgets('tout tient sur un petit téléphone et en grands caractères',
      (tester) async {
    for (final (size, text) in const [
      (Size(320, 640), 1.0),
      (Size(390, 844), 2.0),
      (Size(700, 900), 1.0),
      (Size(1000, 700), 1.5),
    ]) {
      await _show(
          tester,
          AdminOverview(
              tasks: {..._noTask, AdminTask.reports: 120},
              figures: _figures(),
              setup: _done),
          size: size,
          text: text);
      await tester.drag(find.byType(ListView), const Offset(0, -2500));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$size $text');
    }
  });

  test('l\'échelle de la courbe est ronde', () {
    expect([0, 2, 3, 10, 34, 41, 90000].map(WeekBars.top),
        [2, 2, 4, 10, 40, 100, 100000]);
  });

  test('le moment d\'un événement', () {
    final now = DateTime(2027, 1, 2, 9);
    expect(
        momentAgo(DateTime(2027, 1, 2, 8, 48), now: now), 'Il y a 12 minutes');
    expect(momentAgo(DateTime(2027, 1, 2, 8), now: now), 'Il y a 1 heure');
    expect(momentAgo(DateTime(2027, 1, 1, 18, 5), now: now), 'Hier à 18:05');
    expect(momentAgo(DateTime(2026, 12, 1, 7, 5), now: now),
        '1er décembre à 7:05');
  });
}
