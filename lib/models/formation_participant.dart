import 'enums.dart';

/// Inscription d'un candidat à une session, distincte de son profil permanent.
class FormationParticipant {
  final String id;
  final String formationId;
  final String participantId;
  final TrainingEnrollmentStatus enrollmentStatus;
  final TrainingAccessStatus accessStatus;
  final String? decisionNote;
  final String? joinedAt;
  final String? updatedAt;

  const FormationParticipant({
    required this.id,
    required this.formationId,
    required this.participantId,
    this.enrollmentStatus = TrainingEnrollmentStatus.pending,
    this.accessStatus = TrainingAccessStatus.locked,
    this.decisionNote,
    this.joinedAt,
    this.updatedAt,
  });

  bool get isApproved => enrollmentStatus == TrainingEnrollmentStatus.approved;
  bool get canUsePrivateSpace =>
      isApproved && accessStatus == TrainingAccessStatus.active;

  factory FormationParticipant.fromMap(Map<String, dynamic> map) {
    final legacyStatus = map['status'] as String?;
    final legacyAccess = map['access_status'] as String?;
    return FormationParticipant(
      id: map['id'] as String,
      formationId: map['formation_id'] as String,
      participantId: map['participant_id'] as String,
      enrollmentStatus: TrainingEnrollmentStatusX.fromCode(
        map['enrollment_status'] as String? ??
            (legacyStatus == 'active' ? 'APPROVED' : null),
      ),
      accessStatus: TrainingAccessStatusX.fromCode(
        map['access_status_v2'] as String? ??
            (legacyAccess == 'active' ? 'ACTIVE' : null),
      ),
      decisionNote: map['decision_note'] as String?,
      joinedAt: map['joined_at'] as String?,
      updatedAt: map['updated_at'] as String?,
    );
  }
}
