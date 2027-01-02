import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/screens/about_screen.dart';

void main() {
  testWidgets('la présentation tient à l\'écran et mène aux deux espaces',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var candidate = 0;
    for (final size in const [Size(1366, 650), Size(360, 640)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => AboutScreen(
                        onCandidate: () => candidate++, onTrainer: () {}))),
            child: const Text('Ouvrir'),
          ),
        ),
      ));
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('est une plateforme'), findsOneWidget);
      expect(find.textContaining('la plateforme de préparation'), findsNothing);
      expect(find.textContaining('intelligence artificielle'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Je suis candidat'));
      await tester.tap(find.text('Je suis candidat'));
      await tester.pumpAndSettle();
      expect(find.text('Ouvrir'), findsOneWidget);
    }
    expect(candidate, 2);
  });
}
