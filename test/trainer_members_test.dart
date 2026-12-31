import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/models/trainer_card.dart';
import 'package:police_concours_bf/screens/trainer_members_screen.dart';
import 'package:police_concours_bf/widgets/trainer_card_form.dart';

/// Faux serveur. Les règles d'accès elles-mêmes sont testées dans `backend/`.
class _Server extends Fake implements AccountService {
  var online = true;
  var card = const TrainerCard(id: 't', name: 'Centre A', listed: false);
  final links = <String, TrainerLinkStatus>{'Awa': TrainerLinkStatus.pending};

  @override
  Future<List<TrainerLink>> myMembers() async {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    return [
      for (final MapEntry(:key, :value) in links.entries)
        TrainerLink(id: key, name: key, status: value, message: 'Bonjour'),
    ];
  }

  @override
  Future<TrainerCard?> myTrainerCard() async => card;

  @override
  Future<void> saveTrainerCard(TrainerCard edited) async => card = edited;

  @override
  Future<void> reviewTrainerLink(String id, {required bool approved}) async =>
      approved ? links[id] = TrainerLinkStatus.accepted : links.remove(id);

  @override
  Future<void> endTrainerLink(String id) async => links.remove(id);
}

void main() {
  late _Server server;

  setUp(() => AccountService.instance = server = _Server());
  tearDown(() => AccountService.instance = null);

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  testWidgets('accepter une demande, puis retirer le membre', (tester) async {
    await show(tester, const TrainerMembersScreen());
    expect(find.text('Demandes en attente · 1'), findsOneWidget);
    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(find.text('Mes membres · 1'), findsOneWidget);
    expect(find.text('Demandes en attente · 0'), findsOneWidget);
    await tester.tap(find.byTooltip('Retirer ce membre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Mes membres · 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la fiche publique se remplit et s\'enregistre', (tester) async {
    await show(tester, const TrainerMembersScreen());
    await tester.tap(find.text('Ma fiche publique'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Ville'), 'Bobo');
    await tester.tap(find.text('Figurer dans la liste des formateurs'));
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect((server.card.name, server.card.city, server.card.listed),
        ('Centre A', 'Bobo', true));
    expect(find.text('Visible dans la liste des formateurs'), findsOneWidget);
  });

  testWidgets('sans connexion, la page propose de réessayer', (tester) async {
    server.online = false;
    await show(tester, const TrainerMembersScreen());
    expect(find.text('Hors ligne'), findsOneWidget);
    server.online = true;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Demandes en attente · 1'), findsOneWidget);
  });

  testWidgets('seul le nom est demandé pour devenir formateur', (tester) async {
    TrainerCard? sent;
    await show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: TrainerCardForm(
              application: true,
              submitLabel: 'Envoyer',
              onSubmit: (card) async => sent = card,
            ),
          ),
        ));
    await tester.tap(find.text('Envoyer'));
    await tester.pump();
    expect(sent, isNull);
    expect(find.text('Écrivez le nom à afficher.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Centre C');
    await tester.tap(find.text('Envoyer'));
    await tester.pumpAndSettle();
    expect(
        (sent!.name, sent!.listed, sent!.showPhone), ('Centre C', true, false));
  });
}
