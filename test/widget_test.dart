import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/app.dart';
import 'package:police_concours_bf/screens/admin_home_screen.dart';
import 'package:police_concours_bf/screens/formateur_home_screen.dart';
import 'package:police_concours_bf/screens/discover_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';

class TestAppState extends AppState {
  TestAppState({
    this.loadingValue = false,
    this.hasProfileValue = false,
    this.isAdminValue = false,
    this.isFormateurValue = false,
  });

  final bool loadingValue;
  final bool hasProfileValue;
  final bool isAdminValue;
  final bool isFormateurValue;

  @override
  bool get atEntrance => !isAdminValue && !isFormateurValue;
  @override
  bool get loading => loadingValue;

  @override
  bool get hasProfile => hasProfileValue;

  @override
  bool get isAdmin => isAdminValue;

  @override
  bool get isFormateur => isFormateurValue;
}

void main() {
  Future<void> pumpApp(WidgetTester tester, AppState appState) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: appState,
        child: const PoliceConcoursApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  testWidgets(
    'affiche la page de decouverte au demarrage sans profil',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        TestAppState(),
      );

      expect(find.byType(DiscoverScreen), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'restaure l\'espace administrateur meme sans profil candidat',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        TestAppState(isAdminValue: true),
      );

      expect(find.byType(AdminHomeScreen), findsOneWidget);

      await disposeApp(tester);
    },
  );

  testWidgets(
    'restaure l\'espace formateur meme sans profil candidat',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        TestAppState(isFormateurValue: true),
      );

      expect(find.byType(FormateurHomeScreen), findsOneWidget);

      await disposeApp(tester);
    },
  );
}
