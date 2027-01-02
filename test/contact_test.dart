import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/config/contact.dart';
import 'package:police_concours_bf/screens/identification_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/widgets/contact_links.dart';
import 'package:provider/provider.dart';

void main() {
  test('les contacts donnent des liens, rien quand ils sont vides', () {
    List<String> urls(String contact, String whatsApp) => [
          for (final link in contactLinks(contact: contact, whatsApp: whatsApp))
            '${link.url}'
        ];
    expect(urls(' ', ''), isEmpty);
    expect(urls('+226 70 00 00 00', '+226 70 00 00 01'),
        ['https://wa.me/22670000001', 'tel:+22670000000']);
    expect(urls('aide@exemple.bf', ''), ['mailto:aide@exemple.bf']);
  });

  testWidgets('les contacts s\'affichent seulement s\'ils existent',
      (tester) async {
    Future<void> show(List<ContactLink> links) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: ContactLinks(links: links))));
    await show(contactLinks(contact: '', whatsApp: ''));
    expect(find.byType(TextButton), findsNothing);
    await show(contactLinks(contact: '', whatsApp: '+226 70 00 00 01'));
    expect(find.text('WhatsApp : +226 70 00 00 01'), findsOneWidget);
  });

  testWidgets('le parcours se crée sans défiler sur un petit ordinateur',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    // 650 de haut, moins la barre des espaces.
    tester.view.physicalSize = const Size(1366, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: const MaterialApp(home: IdentificationScreen()),
    ));
    await tester.pump();
    expect(tester.getBottomLeft(find.text('Créer mon parcours')).dy,
        lessThan(590));
    expect(tester.takeException(), isNull);
  });
}
