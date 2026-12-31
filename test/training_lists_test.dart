import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/app_database.dart';
import 'package:police_concours_bf/data/repositories/formation_participant_repository.dart';
import 'package:police_concours_bf/data/repositories/formation_repository.dart';
import 'package:police_concours_bf/data/repositories/participant_repository.dart';
import 'package:police_concours_bf/data/repositories/payment_repository.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/formation.dart';
import 'package:police_concours_bf/models/participant.dart';
import 'package:police_concours_bf/models/payment.dart';
import 'package:police_concours_bf/screens/admis_screen.dart';
import 'package:police_concours_bf/screens/participants_screen.dart';
import 'package:police_concours_bf/screens/payments_screen.dart';
import 'package:police_concours_bf/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Deux formations du même formateur : chaque liste ne montre que la sienne.
void main() {
  late Directory folder;
  late Formation officers;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  Future<Formation> create(String name, List<String> people) async {
    final formation = await FormationRepository().create(
        formateurCode: 'centre', name: name, cycle: 'OFFICIER', feeAmount: 100);
    await FormationRepository()
        .setSessionStatus(formation.id, TrainingSessionStatus.open);
    for (final person in people) {
      await ParticipantRepository().add(Participant(
          id: person, name: person, formateurCode: 'centre', admitted: true));
      await FormationParticipantRepository()
          .add(formationId: formation.id, participantId: person);
    }
    return formation;
  }

  Future<void> pay(Formation formation, String person, double amount) =>
      PaymentRepository().add(
          Payment(
              id: '',
              participantId: person,
              participantName: person,
              formationId: formation.id,
              amount: amount,
              expectedAmount: 100,
              status: 'PARTIEL'),
          formateurCode: 'centre');

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('preco_listes_');
    await databaseFactory.setDatabasesPath(folder.path);
    officers = await create('Officiers', ['Awa', 'Issa']);
    final others = await create('Commissaires', ['Moussa']);
    await pay(officers, 'Awa', 30);
    await pay(officers, 'Awa', 20);
    await pay(others, 'Moussa', 90);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    await folder.delete(recursive: true);
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<AppState>(
        create: (_) => AppState(), child: MaterialApp(home: page)));
    await _settle(tester);
    expect(find.text('Officiers'), findsWidgets);
    expect(find.text('Moussa'), findsNothing);
  }

  testWidgets('participants et admis d\'une formation', (tester) async {
    await show(tester, ParticipantsScreen(formation: officers));
    expect(find.text('Awa'), findsOneWidget);
    expect(find.text('Issa'), findsOneWidget);
    expect(find.text('Ajouter'), findsNothing);

    await show(tester, AdmisScreen(formation: officers));
    expect(find.text('2 admis'), findsOneWidget);
  });

  testWidgets('paiements d\'une formation, tous inscrits compris',
      (tester) async {
    await show(tester, PaymentsScreen(formation: officers));
    // Deux versements d'Awa, et Issa qui n'a encore rien versé.
    expect(find.text('50 F'), findsOneWidget);
    expect(find.text('150 F'), findsOneWidget);
    expect(find.text('200 F'), findsOneWidget);

    await tester.tap(find.text('Nouveau'));
    await _settle(tester);
    // Sans participant, le paiement n'ouvrirait l'accès de personne.
    await tester.tap(find.text('Enregistrer'));
    await _settle(tester);
    expect(find.text('Choisissez le participant'), findsOneWidget);
    await tester.tap(find.text('Participant'));
    await _settle(tester);
    expect(find.text('Moussa'), findsNothing);
    expect(find.text('Saisir manuellement'), findsNothing);
    await tester.tap(find.text('Issa').last);
    await _settle(tester);
    // La formation et ses frais sont déjà remplis.
    expect(find.widgetWithText(TextFormField, 'Officiers'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '100'), findsOneWidget);
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}
