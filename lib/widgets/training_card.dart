import 'package:flutter/material.dart';

import '../data/repositories/candidate_training_repository.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';
import 'exam_date.dart';
import 'study_widgets.dart';

/// Une formation suivie par le candidat : séance, documents, groupe, paiements.
class TrainingCard extends StatelessWidget {
  const TrainingCard({
    super.key,
    required this.training,
    this.onOpenGroup,
    this.onOpenDocuments,
    this.onOpenPayments,
    this.onCancel,
  });

  final CandidateTraining training;
  final VoidCallback? onOpenGroup;
  final VoidCallback? onOpenDocuments;
  final VoidCallback? onOpenPayments;
  final VoidCallback? onCancel;

  /// Refusée, annulée ou terminée : la formation passe en bas de page.
  static bool isPast(CandidateTraining training) =>
      training.formation.isReadOnly ||
      switch (training.enrollment.enrollmentStatus) {
        TrainingEnrollmentStatus.refused ||
        TrainingEnrollmentStatus.cancelled =>
          true,
        _ => false,
      };

  /// Groupe et documents s'ouvrent avec l'accès, et restent lisibles après la
  /// formation.
  static bool hasAccess(CandidateTraining training) =>
      training.enrollment.isApproved &&
      training.enrollment.accessStatus != TrainingAccessStatus.locked;

  /// Où en est l'inscription, et ce qu'il reste à attendre.
  static String explain(CandidateTraining training) {
    final note = training.enrollment.decisionNote?.trim() ?? '';
    return switch (training.enrollment.enrollmentStatus) {
      TrainingEnrollmentStatus.pending =>
        'Le formateur doit encore valider votre demande.',
      TrainingEnrollmentStatus.refused => note.isEmpty
          ? 'Le formateur n\'a pas retenu votre demande.'
          : 'Réponse du formateur : $note',
      TrainingEnrollmentStatus.cancelled => 'Vous avez annulé cette demande.',
      TrainingEnrollmentStatus.approved => training.formation.isReadOnly
          ? 'Cette formation est terminée.'
          : switch (training.enrollment.accessStatus) {
              TrainingAccessStatus.active => 'Votre accès est ouvert.',
              TrainingAccessStatus.readOnly =>
                'Vous pouvez lire les échanges, sans y écrire.',
              TrainingAccessStatus.suspended =>
                'Votre accès est suspendu. Contactez votre formateur.',
              TrainingAccessStatus.locked => training.formation.feeAmount > 0
                  ? 'Votre accès s\'ouvrira quand le formateur aura enregistré '
                      'votre paiement.'
                  : 'Le formateur doit encore ouvrir votre accès.',
            },
    };
  }

  static String money(double amount) {
    final digits = amount.round().toString();
    final grouped =
        digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '\u00a0');
    return '$grouped\u00a0F\u00a0CFA';
  }

  @override
  Widget build(BuildContext context) {
    final formation = training.formation;
    final enrollment = training.enrollment;
    final open = hasAccess(training);
    final center = formation.center?.trim() ?? '';
    final meeting = formation.nextMeetingAt;
    final refused =
        enrollment.enrollmentStatus == TrainingEnrollmentStatus.refused;
    return StudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconTile(Icons.school_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardTitle(formation.name),
                    const SizedBox(height: 3),
                    Text(
                        '${center.isEmpty ? '' : '$center · '}'
                        '${enrollment.enrollmentStatus.label} · '
                        '${formation.sessionStatus.label}',
                        style: TextStyle(
                            fontSize: 13,
                            color: refused ? AppTheme.danger : AppTheme.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(explain(training),
              style: TextStyle(color: AppTheme.ink, height: 1.4)),
          const SizedBox(height: 12),
          // Une séance commencée depuis plus de trois heures n'est plus à venir.
          if (enrollment.isApproved &&
              !formation.isReadOnly &&
              meeting != null &&
              meeting.isAfter(
                  DateTime.now().toUtc().subtract(const Duration(hours: 3))))
            _row(
              icon: Icons.event_outlined,
              title: 'Prochaine séance',
              detail: meetingDate(meeting),
            ),
          if (enrollment.isApproved && onOpenDocuments != null)
            _row(
              icon: Icons.folder_open_outlined,
              title: 'Documents du formateur',
              detail: open
                  ? 'Sujets, corrigés et supports'
                  : 'Disponibles quand votre accès sera ouvert',
              onTap: open ? onOpenDocuments : null,
            ),
          if (enrollment.isApproved)
            _row(
              icon: Icons.groups_outlined,
              title: 'Groupe de la formation',
              detail: open
                  ? enrollment.canUsePrivateSpace && !formation.isReadOnly
                      ? 'Discussion réservée aux inscrits'
                      : 'Lecture seule'
                  : 'Disponible quand votre accès sera ouvert',
              onTap: open ? onOpenGroup : null,
            ),
          if (enrollment.isApproved &&
              formation.feeAmount > 0 &&
              onOpenPayments != null)
            _row(
              icon: Icons.payments_outlined,
              title: 'Mes paiements',
              detail: 'Versements et reste à payer',
              onTap: onOpenPayments,
            )
          else if (formation.feeAmount > 0 && !isPast(training))
            _row(
              icon: Icons.payments_outlined,
              title: 'Frais : ${money(formation.feeAmount)}',
              detail: 'À régler directement au formateur',
            ),
          if (onCancel != null &&
              enrollment.enrollmentStatus == TrainingEnrollmentStatus.pending)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: onCancel, child: const Text('Annuler ma demande')),
            ),
        ],
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    required String detail,
    VoidCallback? onTap,
  }) =>
      Column(
        children: [
          const Divider(),
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(icon),
              title: Text(title,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w600)),
              subtitle: Text(detail,
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
              trailing: onTap == null
                  ? null
                  : Icon(Icons.chevron_right, color: AppTheme.muted),
              onTap: onTap,
            ),
          ),
        ],
      );
}
