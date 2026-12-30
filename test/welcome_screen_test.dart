import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/screens/welcome_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('le candidat choisit son concours avec des listes compactes',
      (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(),
        child: const MaterialApp(home: WelcomeScreen()),
      ),
    );

    await tester.tap(find.text('Candidat'));
    await tester.pumpAndSettle();

    expect(find.text('Type de concours'), findsOneWidget);
    expect(find.text('Corps préparé'), findsOneWidget);
    expect(find.text('Concours professionnel'), findsOneWidget);
    expect(find.text('Officier'), findsOneWidget);
  });
}
