import 'enums.dart';

/// Une session de formation encadrée, liée à un concours et à un cycle.
class Formation {
  final String id;
  final String formateurCode;
  final String code;
  final String name;
  final String? description;
  final double feeAmount;
  final String? cycle;
  final String concoursType;
  final bool active;
  final TrainingSessionStatus sessionStatus;
  final String? startsAt;
  final String? endsAt;
  final int? capacity;
  final String? center;

  /// Heure UTC, la même qu'au Burkina Faso.
  final DateTime? nextMeetingAt;

  /// Annoncée aux candidats dans « Autres formations ouvertes ».
  final bool listed;
  final String? createdAt;

  const Formation({
    required this.id,
    required this.formateurCode,
    required this.code,
    required this.name,
    this.description,
    this.feeAmount = 0,
    this.cycle,
    this.concoursType = 'PRO',
    this.active = true,
    this.sessionStatus = TrainingSessionStatus.open,
    this.startsAt,
    this.endsAt,
    this.capacity,
    this.center,
    this.nextMeetingAt,
    this.listed = false,
    this.createdAt,
  });

  bool get acceptsEnrollments =>
      active && sessionStatus == TrainingSessionStatus.open;

  bool get isReadOnly =>
      sessionStatus == TrainingSessionStatus.closed ||
      sessionStatus == TrainingSessionStatus.archived;

  factory Formation.fromMap(Map<String, dynamic> map) {
    return Formation(
      id: map['id'] as String,
      formateurCode: map['formateur_code'] as String,
      code: map['code'] as String,
      name: map['name'] as String,
      description: map['description'] as String?,
      feeAmount: (map['fee_amount'] as num?)?.toDouble() ?? 0,
      cycle: map['cycle'] as String?,
      concoursType: (map['concours_type'] as String?) ?? 'PRO',
      active: (map['active'] as int? ?? 1) == 1,
      sessionStatus: TrainingSessionStatusX.fromCode(
        map['session_status'] as String?,
      ),
      startsAt: map['starts_at'] as String?,
      endsAt: map['ends_at'] as String?,
      capacity: map['capacity'] as int?,
      center: map['center'] as String?,
      nextMeetingAt:
          DateTime.tryParse((map['next_meeting_at'] as String?) ?? '')?.toUtc(),
      listed: map['listed'] == 1,
      createdAt: map['created_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'formateur_code': formateurCode,
      'code': code,
      'name': name,
      'description': description,
      'fee_amount': feeAmount,
      'cycle': cycle,
      'concours_type': concoursType,
      'active': active ? 1 : 0,
      'session_status': sessionStatus.code,
      'starts_at': startsAt,
      'ends_at': endsAt,
      'capacity': capacity,
      'center': center,
      'next_meeting_at': nextMeetingAt?.toIso8601String(),
      'listed': listed ? 1 : 0,
      'created_at': createdAt,
    };
  }
}
