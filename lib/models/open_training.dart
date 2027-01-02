/// Formation annoncée par son formateur, que le candidat ne suit pas encore.
class OpenTraining {
  const OpenTraining({
    required this.id,
    required this.name,
    required this.concoursType,
    this.cycle,
    this.feeAmount = 0,
    this.center,
    this.startsOn,
    this.endsOn,
    this.trainerId = '',
  });

  final String id;
  final String name;
  final String concoursType;
  final String? cycle;
  final double feeAmount;
  final String? center;
  final DateTime? startsOn;
  final DateTime? endsOn;

  /// Vide si le serveur ne l'indique pas.
  final String trainerId;

  factory OpenTraining.fromMap(Map<String, dynamic> map) => OpenTraining(
        id: map['id'] as String,
        name: map['name'] as String,
        concoursType: map['concours_type'] as String,
        cycle: map['cycle'] as String?,
        feeAmount: (map['fee_amount'] as num?)?.toDouble() ?? 0,
        center: map['center'] as String?,
        startsOn: DateTime.tryParse((map['starts_on'] as String?) ?? ''),
        endsOn: DateTime.tryParse((map['ends_on'] as String?) ?? ''),
        trainerId: (map['trainer_id'] as String?) ?? '',
      );
}
