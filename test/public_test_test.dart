import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/public_test.dart';
import 'package:police_concours_bf/navigation/app_sections.dart';
import 'package:police_concours_bf/screens/identification_screen.dart';
import 'package:police_concours_bf/screens/welcome_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';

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

  test('les fonctions qui attendent un serveur sont fermées en test public',
      () {
    final closed = [
      for (final section in candidateSections)
        for (final item in section.items)
          if (item.closed) item.id,
    ];
    expect(closed, kPublicTest ? ['generation', 'forum', 'groupes'] : isEmpty);
  });

  testWidgets('l\'accès réservé disparaît en test public', (tester) async {
    await show(tester, const IdentificationScreen());
    expect(find.text('Accès Formateur / Administrateur'),
        kPublicTest ? findsNothing : findsOneWidget);
  });

  testWidgets('l\'écran d\'accès n\'affiche aucun code', (tester) async {
    await show(tester, const WelcomeScreen());
    await tester.tap(find.text('Administrateur'));
    await tester.pumpAndSettle();
    expect(find.text('Code administrateur'), findsOneWidget);
    expect(find.textContaining('ADMIN-'), findsNothing);
  });
}
