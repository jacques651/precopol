import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/account_service.dart';
import 'package:police_concours_bf/models/account.dart';
import 'package:police_concours_bf/models/ad.dart';
import 'package:police_concours_bf/models/open_training.dart';
import 'package:police_concours_bf/models/trainer_card.dart';
import 'package:police_concours_bf/models/trainer_terms.dart';
import 'package:police_concours_bf/screens/account_screen.dart';
import 'package:police_concours_bf/screens/discover_screen.dart';
import 'package:police_concours_bf/screens/trainer_application_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:police_concours_bf/widgets/trainer_card_form.dart';
import 'package:police_concours_bf/widgets/trainers_list.dart';
import 'package:provider/provider.dart';

class _Server extends Fake implements AccountService {
  var online = true;
  var linksFail = false;
  var empty = false;
  final links = <TrainerLink>[];

  @override
  Future<List<TrainerCard>> publicTrainers() async {
    if (!online) throw const AccountException('Hors ligne', offline: true);
    if (empty) return const [];
    return const [
      TrainerCard(id: 't', name: 'Centre A', city: 'Bobo', bio: 'Vingt ans.'),
      TrainerCard(id: 'moi', name: 'Mon centre'),
    ];
  }

  @override
  Future<List<Ad>> publishedAds({required int limit}) async => const [];

  @override
  Future<List<TrainerLink>> myTrainers() async =>
      linksFail ? throw const AccountException('Panne') : [...links];

  @override
  Future<void> requestTrainerLink(String trainerId,
          {String message = ''}) async =>
      links.add(TrainerLink(
          id: 'l',
          name: 'Centre A',
          trainerId: trainerId,
          message: message,
          status: TrainerLinkStatus.pending));

  @override
  Future<TrainerTerms?> trainerTerms(String trainerId) async => TrainerTerms(
        conditions: 'Payer la moitié à l\'inscription.',
        methods: [
          PaymentMethod(
              name: 'Orange Money',
              number: links.any((l) => l.status == TrainerLinkStatus.accepted)
                  ? '70 00 00 00'
                  : ''),
        ],
        numbersShown: links.any((l) => l.status == TrainerLinkStatus.accepted),
      );

  @override
  Future<List<OpenTraining>> openTrainings() async => const [
        OpenTraining(
            id: 'f1',
            name: 'Droit pénal',
            concoursType: 'PRO',
            feeAmount: 15000,
            trainerId: 't'),
        OpenTraining(
            id: 'f2', name: 'Autre', concoursType: 'PRO', trainerId: 'x'),
      ];

  @override
  Future<void> endTrainerLink(String id) async => links.clear();
}

class _State extends AppState {
  _State({required this.signedIn});

  final bool signedIn;

  @override
  bool get hasProfile => signedIn;

  @override
  Account? get account => signedIn ? _Account() : null;
}

class _Account extends Fake implements Account {
  @override
  String get id => 'moi';
}

void main() {
  late _Server server;

  setUp(() => AccountService.instance = server = _Server());
  tearDown(() => AccountService.instance = null);

  Future<void> show(WidgetTester tester, Widget screen,
      {bool signedIn = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
      create: (_) => _State(signedIn: signedIn),
      child: MaterialApp(home: screen),
    ));
    await tester.pumpAndSettle();
  }

  const list = Scaffold(body: TrainersList(title: Text('Nos formateurs')));

  testWidgets('le candidat demande à suivre un formateur, puis annule',
      (tester) async {
    await show(tester, list, signedIn: true);
    await tester.tap(find.text('Suivre').first);
    await tester.pumpAndSettle();
    expect(find.text('Vingt ans.'), findsOneWidget);
    expect(find.text('Payer la moitié à l\'inscription.'), findsOneWidget);
    expect(find.text('Orange Money'), findsOneWidget);
    expect(find.textContaining('Les numéros s\'affichent'), findsOneWidget);
    expect(find.text('Droit pénal'), findsOneWidget);
    expect(find.text('Autre'), findsNothing);
    await tester.enterText(find.byType(TextField), 'Bonjour');
    await tester.tap(find.text('Envoyer ma demande'));
    await tester.pumpAndSettle();
    expect((server.links.single.trainerId, server.links.single.message),
        ('t', 'Bonjour'));
    await tester.tap(find.text('En attente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler ma demande'));
    await tester.pumpAndSettle();
    expect(find.text('Suivre'), findsOneWidget);
    expect(find.text('Vous'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un membre voit le numéro où payer', (tester) async {
    server.links.add(const TrainerLink(
        id: 'l',
        name: 'Centre A',
        trainerId: 't',
        status: TrainerLinkStatus.accepted));
    await show(tester, list, signedIn: true);
    await tester.tap(find.text('Membre'));
    await tester.pumpAndSettle();
    expect(find.text('70 00 00 00'), findsOneWidget);
    expect(find.text('Ne plus le suivre'), findsOneWidget);
  });

  testWidgets('un visiteur lit la liste, puis ouvre un compte pour suivre',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, list);
    expect(tester.getSemantics(find.text('Centre A')),
        isSemantics(label: 'C\nCentre A\nBobo\nSuivre', isButton: true));
    semantics.dispose();
    await tester.tap(find.text('Centre A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Envoyer ma demande'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(server.links, isEmpty);
  });

  testWidgets('hors ligne, la liste propose de réessayer', (tester) async {
    server.online = false;
    await show(tester, list);
    server.online = true;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Centre A'), findsOneWidget);
  });

  testWidgets('la liste reste lisible sans l\'état des demandes',
      (tester) async {
    server.linksFail = true;
    await show(tester, list, signedIn: true);
    expect(find.text('Centre A'), findsOneWidget);
  });

  testWidgets('avec le serveur, la demande de formateur commence par un compte',
      (tester) async {
    await show(tester, const TrainerApplicationScreen());
    expect(find.byType(TrainerCardForm), findsNothing);
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
  });

  testWidgets('la page publique mène à la liste des formateurs',
      (tester) async {
    await show(tester, const DiscoverScreen());
    final title = find.text('Nos formateurs');
    expect(tester.getTopLeft(title).dy, greaterThan(1200));
    await tester.tap(find.text('Voir les formateurs'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title).dy, lessThan(1200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sans formateur, la page publique n\'en parle pas',
      (tester) async {
    server.empty = true;
    await show(tester, const DiscoverScreen());
    expect(find.text('Voir les formateurs'), findsNothing);
    expect(find.text('Nos formateurs'), findsNothing);
  });
}
