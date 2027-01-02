import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/navigation/app_sections.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/theme/app_theme.dart';
import 'package:police_concours_bf/theme/theme_controller.dart';
import 'package:police_concours_bf/widgets/app_shell.dart';
import 'package:police_concours_bf/widgets/horizon.dart';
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

  testWidgets('ordinateur : le menu du candidat est sur l\'horizon',
      (tester) async {
    await _pump(tester, const Size(1366, 768));
    expect(
        find.descendant(
            of: find.byType(AppShell), matching: find.text('Espace candidat')),
        findsNothing);
    expect(find.byType(HorizonMenu), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    for (final section in candidateSections) {
      expect(find.text(section.label), findsWidgets, reason: section.id);
    }
    // Les fonctions sont dans leur rubrique, plus dans le menu.
    expect(find.text('Composer mon quiz'), findsNothing);
    await _close(tester);
  });

  testWidgets('revenir sur la fenêtre ne met pas « Accueil » en évidence',
      (tester) async {
    await _pump(tester, const Size(1366, 768), _TrainerState());
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic);
    final entry = find.ancestor(
        of: find.text('Contenus'), matching: find.byType(InkWell));
    Border border() => ((tester
            .widget<Ink>(find.descendant(of: entry, matching: find.byType(Ink)))
            .decoration! as BoxDecoration)
        .border! as Border);
    final node = Focus.of(tester.element(find.text('Contenus')));
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(border().top.color, Colors.transparent);
    expect(tester.widget<InkWell>(entry).focusColor, Colors.transparent);
    await _close(tester);
  });

  testWidgets('téléphone : même menu, sans onglets en bas', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(
        find.descendant(
            of: find.byType(AppShell), matching: find.text('Espace candidat')),
        findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(HorizonMenu), findsOneWidget);

    await tester.tap(find.text('Cours'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ShellNav.instance.tab, 1);
    expect(find.text('Fiches de révision'), findsOneWidget);
    await _close(tester);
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
        expect(find.bySemanticsLabel('Assistant'), findsOneWidget);
        expect(find.bySemanticsLabel('Mon profil'), findsOneWidget);
      }
      await _close(tester);
    }
    semantics.dispose();
  });

  testWidgets(
      'une page ouverte garde le menu sur ordinateur, pas sur téléphone',
      (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (size, menus) in const [
      (Size(1366, 768), 1),
      (Size(390, 844), 0),
    ]) {
      await _pump(tester, size);
      unawaited(ShellNav.instance.open(accountItem, section: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(HorizonMenu), findsNWidgets(menus));
      expect(find.bySemanticsLabel('Cours'), findsNWidgets(menus));
      ShellNav.instance.navigatorKey.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(HorizonMenu), findsOneWidget);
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

  testWidgets('en descendant, le ciel se replie et le menu reste',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: MaterialApp(
        home: HorizonScaffold(
          sections: candidateSections,
          pages: [
            for (final section in candidateSections)
              ListView(children: [
                for (var i = 0; i < 40; i++)
                  SizedBox(height: 60, child: Text('${section.id} $i')),
              ]),
          ],
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    double menu() => tester.getTopLeft(find.byType(HorizonMenu)).dy;
    final open = menu();
    expect(open, greaterThan(kToolbarHeight + 60));
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(menu(), kToolbarHeight);
    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(menu(), open);
    await _close(tester);
  });

  testWidgets('l\'accueil du candidat montre tout ce qu\'il peut faire',
      (tester) async {
    for (final size in const [Size(1366, 768), Size(360, 640)]) {
      await _pump(tester, size);
      for (final action in [
        'Lire les cours',
        'Faire un quiz',
        'Passer un examen',
        'Voir les annales',
        'Suivre une formation',
        'Poser une question',
      ]) {
        expect(find.text(action, skipOffstage: false), findsOneWidget);
      }
      await tester.ensureVisible(find.text('Poser une question'));
      await tester.pump();
      await tester.tap(find.text('Poser une question'));
      await tester.pump();
      expect(ShellNav.instance.tab, 4);
      await ShellNav.instance.selectSection(0);
      await _close(tester);
    }
  });

  testWidgets('pendant une épreuve, l\'assistant et le profil sont masqués',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const Size(390, 844));
    ShellNav.instance.beginExercise();
    await tester.pump();
    expect(find.bySemanticsLabel('Assistant'), findsNothing);
    ShellNav.instance.endExercise();
    await tester.pump();
    expect(find.bySemanticsLabel('Assistant'), findsOneWidget);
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

  test('chaque espace garde peu de menus et toutes ses fonctions', () {
    List<String> menus(UserRole role) =>
        [for (final section in sectionsFor(role)) section.label];
    Set<String> tools(UserRole role) => {
          for (final section in sectionsFor(role))
            for (final item in section.items) item.id,
        };
    expect(menus(UserRole.formateur),
        ['Accueil', 'Mes formations', 'Contenus', 'Promotion']);
    expect(menus(UserRole.admin), [
      'Tableau de bord',
      'Utilisateurs',
      'Contenus',
      'Offres',
      'Paramètres'
    ]);
    expect(
        tools(UserRole.formateur),
        containsAll([
          'participants', 'paiements', 'admis', //
          'sujets', 'banque', 'assistant'
        ]));
    expect(
        tools(UserRole.admin),
        containsAll([
          'demandes',
          'programmes',
          'qcm',
          'banque',
          'epreuves',
          'annales'
        ]));
  });

  test('chaque fonction figure une seule fois par espace', () {
    for (final role in UserRole.values) {
      final ids = [
        for (final section in sectionsFor(role))
          for (final item in section.items) item.id,
      ];
      expect(ids.toSet().length, ids.length, reason: role.name);
    }
  });
}
