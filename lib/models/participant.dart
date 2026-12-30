/// Participant inscrit chez un formateur (stockage local).
class Participant {
  final String id;
  final String name;
  final String? phone;
  final String? email;
  final String? cycle; // code Cycle
  final String concoursType; // 'PRO' / 'DIRECT'
  final String? formateurCode;
  final String? groupe;
  final String? note;
  final bool admitted;
  final String? rankLabel; // ex. « Major », « 3e », mention
  final String? createdAt;

  const Participant({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.cycle,
    this.concoursType = 'PRO',
    this.formateurCode,
    this.groupe,
    this.note,
    this.admitted = false,
    this.rankLabel,
    this.createdAt,
  });

  factory Participant.fromMap(Map<String, Object?> m) => Participant(
        id: m['id'] as String,
        name: (m['name'] as String?) ?? '',
        phone: m['phone'] as String?,
        email: m['email'] as String?,
        cycle: m['cycle'] as String?,
        concoursType: (m['concours_type'] as String?) ?? 'PRO',
        formateurCode: m['formateur_code'] as String?,
        groupe: m['groupe'] as String?,
        note: m['note'] as String?,
        admitted: ((m['admitted'] as int?) ?? 0) == 1,
        rankLabel: m['rank_label'] as String?,
        createdAt: m['created_at'] as String?,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'cycle': cycle,
        'concours_type': concoursType,
        'formateur_code': formateurCode,
        'groupe': groupe,
        'note': note,
        'admitted': admitted ? 1 : 0,
        'rank_label': rankLabel,
        'created_at': createdAt,
      };

  Participant copyWith({
    String? name,
    String? phone,
    String? email,
    String? cycle,
    String? concoursType,
    String? formateurCode,
    String? groupe,
    String? note,
    bool? admitted,
    String? rankLabel,
  }) =>
      Participant(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        email: email ?? this.email,
        cycle: cycle ?? this.cycle,
        concoursType: concoursType ?? this.concoursType,
        formateurCode: formateurCode ?? this.formateurCode,
        groupe: groupe ?? this.groupe,
        note: note ?? this.note,
        admitted: admitted ?? this.admitted,
        rankLabel: rankLabel ?? this.rankLabel,
        createdAt: createdAt,
      );
}
