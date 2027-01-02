import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/widgets/admin_header_bar.dart';

void main() {
  testWidgets('affiche le titre et déclenche les actions administrateur',
      (tester) async {
    var refreshed = false;
    var loggedOut = false;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AdminHeaderBar(
          title: 'Paramètres',
          onRefresh: () => refreshed = true,
          onLogout: () => loggedOut = true,
        ),
      ),
    ));

    expect(find.text('Paramètres'), findsOneWidget);
    await tester.tap(find.byTooltip('Actualiser'));
    await tester.tap(find.byTooltip('Quitter'));

    expect(refreshed, isTrue);
    expect(loggedOut, isTrue);
  });
}
