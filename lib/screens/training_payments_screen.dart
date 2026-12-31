import 'package:flutter/material.dart';

import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/payment_repository.dart';
import '../models/payment.dart';
import '../theme/app_theme.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/training_card.dart';

/// Versements du candidat pour une formation, en lecture seule.
class TrainingPaymentsScreen extends StatelessWidget {
  const TrainingPaymentsScreen({super.key, required this.training});

  final CandidateTraining training;

  Widget _total(String label, double amount) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: TextStyle(color: AppTheme.muted))),
            Text(TrainingCard.money(amount),
                style: TextStyle(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
      );

  Widget _payment(Payment payment) {
    final date = DateTime.tryParse(payment.paidAt ?? payment.createdAt ?? '');
    return Column(children: [
      const Divider(),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date == null ? '·' : longDate(date.toUtc()),
                    style: TextStyle(color: AppTheme.ink)),
                if ((payment.method ?? '').isNotEmpty)
                  Text(payment.method!,
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
              ],
            ),
          ),
          Text(TrainingCard.money(payment.amount),
              style: TextStyle(
                  color: AppTheme.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final fee = training.formation.feeAmount;
    return Scaffold(
      appBar: AppBar(title: const Text('Mes paiements')),
      body: PageBody.narrow(
        child: FutureBuilder<List<Payment>>(
          future: PaymentRepository().forTraining(
              participantId: training.enrollment.participantId,
              formationId: training.formation.id),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                  child: Text('Cette page n\'a pas pu être chargée.'));
            }
            final payments = snapshot.data;
            if (payments == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final paid = payments.fold(0.0, (sum, p) => sum + p.amount);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              children: [
                StudyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CardTitle(training.formation.name),
                      const SizedBox(height: 10),
                      _total('Prix de la formation', fee),
                      _total('Total versé', paid),
                      _total('Reste à payer', paid >= fee ? 0 : fee - paid),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                StudyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CardTitle('Versements'),
                      const SizedBox(height: 8),
                      if (payments.isEmpty)
                        Text('Aucun versement enregistré pour le moment.',
                            style: TextStyle(color: AppTheme.muted)),
                      for (final payment in payments) _payment(payment),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                    'Vous réglez directement votre formateur, qui note ici '
                    'chaque versement. En cas d\'erreur, contactez-le.',
                    style: TextStyle(color: AppTheme.muted, height: 1.4)),
              ],
            );
          },
        ),
      ),
    );
  }
}
