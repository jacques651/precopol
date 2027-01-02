import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/config/public_test.dart';
import 'package:police_concours_bf/config/server_config.dart';
import 'package:police_concours_bf/data/local_sharing.dart';
import 'package:police_concours_bf/data/sharing_service.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/screens/admin_login_screen.dart';
import 'package:police_concours_bf/screens/discover_screen.dart';
import 'package:police_concours_bf/screens/main_scaffold.dart';
import 'package:police_concours_bf/screens/welcome_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/widgets/premium_gate.dart';
import 'package:police_concours_bf/widgets/public_guide.dart';
import 'package:police_concours_bf/widgets/space_bar.dart';
import 'package:provider/provider.dart';

/// Change d'espace sans base de données.
class _MemoryState extends AppState {
  var _space = UserRole.candidat;
  var _public = false;

  @override
  bool get atEntrance => _public;

  @override
  void openEntrance() {
    _public = true;
    notifyListeners();
  }

  @override
  Future<void> switchToCandidat() async => _enter(UserRole.candidat);

  void _enter(UserRole space) {
    _space = space;
    _public = false;
    notifyListeners();
  }

  @override
  bool get loading => false;
  @override
  bool get hasProfile => true;
  @override
  String get formateurName => 'Centre de test';
  @override
  UserRole get role => _space;
  @override
  Future<bool> enterFormateur({String name = '', String code = ''}) async {
    expect(name, isNotEmpty);
    expect(code, isNotEmpty);
    _enter(UserRole.formateur);
    return true;
  }

  @override
  Future<bool> enterAdmin(
      {String identifier = '', String password = ''}) async {
    _enter(UserRole.admin);
    return true;
  }
}

/// À lancer aussi avec `--dart-define=PUBLIC_TEST=true`.
void main() {
  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: MaterialApp(home: screen),
    ));
    await tester.pump();
  }

  test('la version de test ne se relie jamais au serveur commun', () {
    if (kPublicTest) expect(ServerConfig.isConfigured, isFalse);
    expect(SharingService.instance, kPublicTest ? isA<LocalSharing>() : isNull);
  });

  testWidgets('la page publique explique les concours, les étapes et les prix',
      (tester) async {
    await show(tester, const DiscoverScreen());
    expect(find.textContaining('Bienvenue sur la plateforme'), findsOneWidget);
    expect(find.text('Ce n\'est pas le site officiel des concours.'),
        findsOneWidget);
    expect(find.byType(SunrisePicture), findsOneWidget);
    for (final text in [
      'Apprenez',
      'Quels concours puis-je préparer ?',
      'Est-ce gratuit ?',
    ]) {
      await tester.scrollUntilVisible(find.text(text), 200);
    }
    // Les réponses sont repliées : la page reste courte.
    for (final (question, answer) in [
      ('Est-ce gratuit ?', 'Créer son parcours est gratuit'),
      (
        'Quels concours puis-je préparer ?',
        'sous-officier, officier, commissaire'
      ),
    ]) {
      await tester.ensureVisible(find.text(question));
      await tester.pumpAndSettle();
      expect(find.textContaining(answer), findsNothing);
      await tester.tap(find.text(question));
      await tester.pumpAndSettle();
      expect(find.textContaining(answer), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('seul le bouton administrateur est dans la barre publique',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    final state = _MemoryState()..openEntrance();
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const MaterialApp(home: SpaceBar(child: SizedBox())),
    ));
    expect(find.text('Espace public'), findsOneWidget);
    expect(find.text('Administrateur'), findsOneWidget);
    for (final gone in ['Public', 'Candidat', 'Formateur']) {
      expect(find.text(gone), findsNothing);
    }
    await state.switchToCandidat();
    await tester.pump();
    expect(find.text('Espace candidat'), findsOneWidget);
    expect(find.text('Administrateur'), findsNothing);
    await tester.tap(find.text('Accueil public'));
    await tester.pump();
    expect(find.text('Espace public'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('en test, le formateur entre sans attendre de validation',
      (tester) async {
    final state = _MemoryState()..openEntrance();
    await openTestTrainer(state);
    expect(state.role == UserRole.formateur, kPublicTest);
  });

  testWidgets('un contenu Premium est ouvert en test public', (tester) async {
    if (!kPublicTest) return;
    await show(
        tester,
        PremiumGate(
          reserved: true,
          received: true,
          what: 'Ce corrigé',
          onReceived: () async {},
          child: (_) => const Text('Corrigé complet'),
        ));
    expect(find.text('Corrigé complet'), findsOneWidget);
  });

  testWidgets('une personne déjà inscrite arrive aussi dans l\'espace public',
      (tester) async {
    final state = _MemoryState()..openEntrance();
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: state, child: const PoliceConcoursApp()));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DiscoverScreen), findsOneWidget);
    expect(find.byType(SunrisePicture), findsOneWidget);
    await tester.tap(find.text('Je suis candidat'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MainScaffold), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('le bouton administrateur demande toujours une connexion',
      (tester) async {
    final state = _MemoryState()..openEntrance();
    await tester.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: state, child: const PoliceConcoursApp()));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Administrateur'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(AdminLoginScreen), findsOneWidget);
    expect(state.role, isNot(UserRole.admin));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('la page de démarrage propose une question d\'essai',
      (tester) async {
    await show(tester, const DiscoverScreen());
    expect(find.text('Je suis candidat'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Le gouverneur'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Le procureur du Faso'));
    await tester.pump();
    expect(find.textContaining('Bonne réponse'), findsOneWidget);
    await tester.ensureVisible(find.text('Continuer l\'entraînement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer l\'entraînement'));
    await tester.pumpAndSettle();
    expect(find.text('Créer mon parcours'), findsOneWidget);
  });

  testWidgets('l\'écran d\'accès n\'affiche aucun code', (tester) async {
    await show(tester, const WelcomeScreen());
    await tester.tap(find.text('Administrateur'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminLoginScreen), findsOneWidget);
    expect(find.textContaining('ADMIN-'), findsNothing);
  });
}
