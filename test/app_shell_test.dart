import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/features.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/navigation/app_sections.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/theme/app_theme.dart';
import 'package:police_concours_bf/theme/theme_controller.dart';
import 'package:police_concours_bf/widgets/app_shell.dart';
import 'package:police_concours_bf/widgets/horizon.dart';
import 'package:police_concours_bf/widgets/menu_cards.dart';
import 'package:provider/provider.dart';

class _CandidateState extends AppState {
  @override
  bool get atEntrance => false;
  @override
  bool get loading => false;
  @override
  bool get hasProfile => true;
}

class _TrainerState extends _CandidateState {
  @override
  bool get isFormateur => true;
  @override
  String get formateurName => 'Centre Essai';
}

class _AdminState extends _CandidateState {
  @override
  bool get isAdmin => true;
}

Future<void> _pump(WidgetTester tester, Size size, [AppState? state]) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  ThemeController.instance.refresh();
  await tester.pumpWidget(ChangeNotifierProvider<AppState>(
    create: (_) => state ?? _CandidateState(),
    child: const PoliceConcoursApp(),
  ));
  await tester.pump(const Duration(seconds: 3));
}

Future<void> _close(WidgetTester tester) async {
  ShellNav.instance.syncRole(null);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

void main() {
  testWidgets('un lecteur d\'écran trouve le menu quand une page est ouverte',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const Size(1366, 768));
    expect(find.bySemanticsLabel('Cours'), findsOneWidget);
    semantics.dispose();
    await _close(tester);
  });

  testWidgets('ordinateur : des cartes à l\'accueil, des icônes ailleurs',
      (tester) async {
    await _pump(tester, const Size(1366, 768));
    expect(find.byType(MenuCards), findsOneWidget);
    expect(find.byType(MenuStrip), findsNothing);
    expect(find.byType(PhoneBar), findsNothing);
    for (final card in menuFor(UserRole.candidat).single.cards) {
      expect(find.text(card.label), findsOneWidget, reason: card.id);
    }
    await tester.tap(find.text('Cours'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ShellNav.instance.tab, 1);
    expect(find.byType(MenuStrip), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(MenuStrip), matching: find.text('Accueil')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MenuStrip), findsNothing);
    await _close(tester);
  });

  testWidgets('survoler une carte affiche son information', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await _pump(tester, const Size(1366, 768));
    final card = menuCard(UserRole.candidat, 'annales')!;
    bool shown() => find
        .textContaining(card.subtitle, findRichText: true)
        .evaluate()
        .isNotEmpty;
    expect(shown(), isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Annales')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(shown(), isTrue);
    await mouse.removePointer();
    debugDefaultTargetPlatformOverride = null;
    await _close(tester);
  });

  testWidgets('revenir sur la fenêtre ne met aucune carte en évidence',
      (tester) async {
    await _pump(tester, const Size(1366, 768), _TrainerState());
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic);
    final entry = find
        .ancestor(of: find.text('Sujets'), matching: find.byType(InkWell))
        .first;
    Color border() => tester
        .widgetList<AnimatedContainer>(find.descendant(
            of: entry, matching: find.byType(AnimatedContainer)))
        .map((box) => (box.decoration! as BoxDecoration).border)
        .whereType<Border>()
        .single
        .top
        .color;
    final node = Focus.of(tester.element(find.text('Sujets')));
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(border(), AppTheme.border);
    await _close(tester);
  });

  testWidgets('téléphone : l\'information est écrite, le menu est en bas',
      (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.text('Anciens sujets et corrigés'), findsOneWidget);
    Finder bar(String label) =>
        find.descendant(of: find.byType(PhoneBar), matching: find.text(label));
    await tester.tap(bar('Cours'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ShellNav.instance.tab, 1);
    expect(find.text('Fiches de révision'), findsOneWidget);

    await tester.tap(bar('Menu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Toutes les rubriques'), findsOneWidget);
    await tester.tap(find.text('Formations'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Toutes les rubriques'), findsNothing);
    expect(ShellNav.instance.tab, 3);
    await _close(tester);
  });

  testWidgets('chaque espace a ses cartes, sans débordement', (tester) async {
    for (final size in const [
      Size(1366, 650),
      Size(1000, 700),
      Size(700, 900),
      Size(360, 640),
    ]) {
      for (final (role, state) in [
        (UserRole.formateur, _TrainerState()),
        (UserRole.admin, _AdminState()),
      ]) {
        await _pump(tester, size, state);
        expect(tester.takeException(), isNull);
        for (final group in menuFor(role)) {
          for (final card in group.cards) {
            expect(find.text(card.label), findsWidgets, reason: card.id);
          }
        }
        unawaited(ShellNav.instance.open(
            NavItem(
                id: 'essai',
                icon: Icons.abc,
                label: '',
                subtitle: '',
                builder: (_) => const Scaffold()),
            section: 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: '$role $size');
        await _close(tester);
      }
    }
  });

  testWidgets('le mode sombre s\'applique aux pages déjà affichées',
      (tester) async {
    await _pump(tester, const Size(1366, 768));
    await ShellNav.instance.selectSection(1);
    await tester.pump(const Duration(milliseconds: 600));
    Color title() =>
        tester.widget<Text>(find.text('Toute la documentation')).style!.color!;
    final light = title();
    expect(light, AppTheme.muted);

    AppTheme.isDark = true;
    // Même chemin que le bouton, sans écrire dans la base.
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    ThemeController.instance.notifyListeners();
    await tester.pump();
    expect(title(), AppTheme.muted);
    expect(title(), isNot(light));

    AppTheme.isDark = false;
    await _close(tester);
  });

  testWidgets('l\'assistant et le profil sont en haut de chaque page',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final size in const [Size(1366, 768), Size(390, 844)]) {
      await _pump(tester, size);
      // Le forum, dernier, lit la base dès son ouverture.
      for (var i = 0; i < candidateSections.length - 1; i++) {
        await ShellNav.instance.selectSection(i);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.bySemanticsLabel('Assistant'),
            kAiReady ? findsOneWidget : findsNothing);
        expect(find.bySemanticsLabel('Mon profil'), findsOneWidget);
      }
      await _close(tester);
    }
    semantics.dispose();
  });

  testWidgets('une page ouverte garde le menu', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (size, menu) in const [
      (Size(1366, 768), MenuStrip),
      (Size(390, 844), PhoneBar),
    ]) {
      await _pump(tester, size);
      unawaited(ShellNav.instance.open(accountItem, section: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(menu), findsOneWidget);
      expect(find.bySemanticsLabel('Cours'), findsOneWidget);
      ShellNav.instance.navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(MenuCards), findsOneWidget);
      await _close(tester);
    }
    semantics.dispose();
  });

  testWidgets('le menu tient sur les petits écrans et avec un texte agrandi',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in const [Size(320, 568), Size(740, 360)]) {
      await _pump(tester, size);
      for (var i = 0; i < 2; i++) {
        await ShellNav.instance.selectSection(i);
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.takeException(), isNull);
      }
      await _close(tester);
    }
  });

  testWidgets('en descendant, le ciel se replie', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: SkyPage(
        title: 'Bonjour',
        child: ListView(children: [
          for (var i = 0; i < 40; i++) SizedBox(height: 60, child: Text('$i')),
        ]),
      ),
    ));
    double content() => tester.getTopLeft(find.byType(ListView)).dy;
    expect(content(), 150);
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(content(), kToolbarHeight);
    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(content(), 150);
  });

  testWidgets('pendant une épreuve, l\'assistant et le profil sont masqués',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const Size(390, 844));
    ShellNav.instance.beginExercise();
    await tester.pump();
    expect(find.bySemanticsLabel('Assistant'), findsNothing);
    expect(find.byType(PhoneBar), findsNothing);
    ShellNav.instance.endExercise();
    await tester.pump();
    expect(find.bySemanticsLabel('Assistant'),
        kAiReady ? findsOneWidget : findsNothing);
    await _close(tester);
    semantics.dispose();
  });

  testWidgets('le profil réunit la progression et le compte', (tester) async {
    await _pump(tester, const Size(1366, 768));
    await ShellNav.instance.selectSection(2);
    unawaited(ShellNav.instance.open(accountItem, section: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Réussite par thème'), findsOneWidget);
    await tester.tap(find.text('Mon compte'));
    await tester.pump();
    expect(find.text('Date de mon concours'), findsOneWidget);
    expect(find.text('Réglages IA'), findsNothing);
    expect(find.textContaining('Premium'), findsNothing);
    await _close(tester);
  });

  testWidgets('le formateur ouvre son profil depuis chaque page',
      (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    ThemeController.instance.refresh();
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => _TrainerState(),
      child: const PoliceConcoursApp(),
    ));
    await tester.pump(const Duration(seconds: 3));
    expect(find.bySemanticsLabel('Assistant'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Mon profil'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Mon centre'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Centre Essai'), findsOneWidget);
    expect(find.text('Quitter l\'espace formateur'), findsOneWidget);
    await _close(tester);
    semantics.dispose();
  });

  test('chaque espace garde toutes ses fonctions', () {
    Set<String> cards(UserRole role) => {
          for (final group in menuFor(role))
            for (final card in group.cards) card.id,
        };
    expect(
        cards(UserRole.candidat),
        containsAll([
          'cours', 'quiz', 'examens', 'annales', 'formations', 'forum' //
        ]));
    expect(
        cards(UserRole.formateur),
        containsAll([
          'formations', 'participants', 'paiements', 'admis', //
          'sujets', 'banque', if (kAiReady) 'assistant', 'promotion'
        ]));
    expect(
        cards(UserRole.admin),
        containsAll([
          'demandes', 'formateurs', 'programmes', 'qcm', 'fiches', 'banque', //
          'epreuves', 'annales', 'offres', 'parametres'
        ]));
  });

  test('chaque fonction figure une seule fois par espace', () {
    for (final role in UserRole.values) {
      final ids = [
        for (final group in menuFor(role))
          for (final card in group.cards) card.id,
        for (final section in sectionsFor(role))
          for (final item in section.items) item.id,
      ];
      expect(ids.toSet().length, ids.length, reason: role.name);
    }
  });
}
