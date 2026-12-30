import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/navigation/app_sections.dart';
import 'package:police_concours_bf/navigation/shell_nav.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/theme/app_theme.dart';
import 'package:police_concours_bf/theme/theme_controller.dart';
import 'package:provider/provider.dart';

class _CandidateState extends AppState {
  @override
  bool get loading => false;
  @override
  bool get hasProfile => true;
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  ThemeController.instance.refresh();
  await tester.pumpWidget(ChangeNotifierProvider<AppState>(
    create: (_) => _CandidateState(),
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
    expect(find.bySemanticsLabel('Apprendre'), findsOneWidget);
    semantics.dispose();
    await _close(tester);
  });

  testWidgets('ordinateur : menu latéral, sans onglets en bas', (tester) async {
    await _pump(tester, const Size(1366, 768));
    expect(find.text('Espace candidat'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Forums de session'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('revenir sur la fenêtre ne met pas « Accueil » en évidence',
      (tester) async {
    await _pump(tester, const Size(1366, 768));
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic);
    final entry = find.ancestor(
        of: find.text('Apprendre'), matching: find.byType(InkWell));
    Border border() => ((tester
            .widget<Ink>(find.descendant(of: entry, matching: find.byType(Ink)))
            .decoration! as BoxDecoration)
        .border! as Border);
    final node = Focus.of(tester.element(find.text('Apprendre')));
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(border().top.color, Colors.transparent);
    expect(tester.widget<InkWell>(entry).focusColor, Colors.transparent);
    await _close(tester);
  });

  testWidgets('téléphone : onglets en bas, sans menu latéral', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.text('Espace candidat'), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('Apprendre'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(ShellNav.instance.tab, 1);
    expect(find.text('Annales et corrigés'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('le mode sombre s\'applique aux pages déjà affichées',
      (tester) async {
    await _pump(tester, const Size(1366, 768));
    Color title() =>
        tester.widget<Text>(find.text('Continuer à réviser')).style!.color!;
    expect(title(), const Color(0xFF0F172A));

    AppTheme.isDark = true;
    // Même chemin que le bouton, sans écrire dans la base.
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    ThemeController.instance.notifyListeners();
    await tester.pump();
    expect(title(), const Color(0xFFF1F5F4));

    AppTheme.isDark = false;
    await _close(tester);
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
