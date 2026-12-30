import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/widgets/admin_header_bar.dart';

void main() {
  testWidgets('affiche le badge et declenche les actions administrateur',
      (tester) async {
    var openedRequests = false;
    var refreshed = false;
    var loggedOut = false;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        appBar: AdminHeaderBar(
          pendingRequests: 3,
          onOpenRequests: () => openedRequests = true,
          onRefresh: () => refreshed = true,
          onLogout: () => loggedOut = true,
        ),
      ),
    ));

    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byTooltip('Demandes en attente'));
    await tester.tap(find.byTooltip('Actualiser'));
    await tester.tap(find.byTooltip('Quitter'));

    expect(openedRequests, isTrue);
    expect(refreshed, isTrue);
    expect(loggedOut, isTrue);
  });
}
