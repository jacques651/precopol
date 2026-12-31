import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/data/repositories/candidate_training_repository.dart';
import 'package:police_concours_bf/models/enums.dart';
import 'package:police_concours_bf/models/formation.dart';
import 'package:police_concours_bf/models/formation_participant.dart';
import 'package:police_concours_bf/widgets/training_card.dart';

CandidateTraining training({
  TrainingEnrollmentStatus status = TrainingEnrollmentStatus.approved,
  TrainingAccessStatus access = TrainingAccessStatus.active,
  TrainingSessionStatus session = TrainingSessionStatus.active,
  double fee = 0,
  DateTime? meeting,
  String? note,
}) =>
    CandidateTraining(
      formation: Formation(
          id: 's',
          formateurCode: 'f',
          code: 'FORM-1',
          name: 'Préparation Officier',
          feeAmount: fee,
          center: 'Centre A',
          nextMeetingAt: meeting,
          sessionStatus: session),
      enrollment: FormationParticipant(
          id: 'e',
          formationId: 's',
          participantId: 'awa',
          enrollmentStatus: status,
          accessStatus: access,
          decisionNote: note),
    );

void main() {
  testWidgets('une formation validée montre ses lignes dans l\'ordre',
      (tester) async {
    Future<void> show(CandidateTraining item) => tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: TrainingCard(
                    training: item,
                    onOpenGroup: () {},
                    onOpenDocuments: () {},
                    onOpenPayments: () {})))));
    const labels = [
      'Prochaine séance',
      'Documents du formateur',
      'Groupe de la formation',
      'Mes paiements',
    ];
    final now = DateTime.now().toUtc();
    await show(training(fee: 5000, meeting: now.add(const Duration(days: 1))));
    final tops = [
      for (final label in labels) tester.getTopLeft(find.text(label)).dy
    ];
    expect(tops, [...tops]..sort());
    expect(find.textContaining('Centre A · '), findsOneWidget);

    // Séance passée : rien n'est annoncé.
    await show(training(meeting: now.subtract(const Duration(days: 1))));
    expect(find.text('Prochaine séance'), findsNothing);
    expect(find.text('Mes paiements'), findsNothing);
  });

  Future<({int groups, int cancels})> tapAll(
      WidgetTester tester, CandidateTraining item) async {
    var groups = 0, cancels = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TrainingCard(
                training: item,
                onOpenGroup: () => groups++,
                onCancel: () => cancels++))));
    for (final label in ['Groupe de la formation', 'Annuler ma demande']) {
      if (find.text(label).evaluate().isNotEmpty) {
        await tester.tap(find.text(label));
      }
    }
    return (groups: groups, cancels: cancels);
  }

  testWidgets('une demande en attente peut être annulée, sans groupe',
      (tester) async {
    final taps = await tapAll(
        tester,
        training(
            status: TrainingEnrollmentStatus.pending,
            access: TrainingAccessStatus.locked,
            session: TrainingSessionStatus.open));
    expect(taps, (groups: 0, cancels: 1));
    expect(find.text('Groupe de la formation'), findsNothing);
  });

  testWidgets('le groupe s\'ouvre avec l\'accès', (tester) async {
    expect(await tapAll(tester, training()), (groups: 1, cancels: 0));
  });

  testWidgets('sans paiement enregistré, le groupe reste fermé',
      (tester) async {
    final taps = await tapAll(
        tester, training(access: TrainingAccessStatus.locked, fee: 25000));
    expect(taps, (groups: 0, cancels: 0));
    expect(find.textContaining('enregistré votre paiement'), findsOneWidget);
    expect(find.textContaining('25\u00a0000\u00a0F\u00a0CFA'), findsOneWidget);
  });

  testWidgets('une formation close reste lisible', (tester) async {
    final item = training(session: TrainingSessionStatus.closed);
    expect(TrainingCard.isPast(item), isTrue);
    expect((await tapAll(tester, item)).groups, 1);
    expect(find.text('Lecture seule'), findsOneWidget);
  });

  test('un refus montre la réponse du formateur', () {
    final item = training(
        status: TrainingEnrollmentStatus.refused, note: 'Session complète');
    expect(TrainingCard.isPast(item), isTrue);
    expect(TrainingCard.explain(item), contains('Session complète'));
  });

  test('les montants sont groupés par milliers', () {
    expect(TrainingCard.money(500), '500\u00a0F\u00a0CFA');
    expect(TrainingCard.money(1250000), '1\u00a0250\u00a0000\u00a0F\u00a0CFA');
  });
}
