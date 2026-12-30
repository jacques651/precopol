/// Code d'accès formateur généré par l'administrateur.
class FormateurCode {
  final String code;
  final String? label; // ex. « Centre Ouaga 2000 »
  final bool active;
  final String? usedBy; // nom du formateur qui l'a activé (facultatif)
  final String? createdAt;

  const FormateurCode({
    required this.code,
    this.label,
    this.active = true,
    this.usedBy,
    this.createdAt,
  });

  factory FormateurCode.fromMap(Map<String, Object?> m) => FormateurCode(
        code: m['code'] as String,
        label: m['label'] as String?,
        active: ((m['active'] as int?) ?? 1) == 1,
        usedBy: m['used_by'] as String?,
        createdAt: m['created_at'] as String?,
      );

  Map<String, Object?> toMap() => {
        'code': code,
        'label': label,
        'active': active ? 1 : 0,
        'used_by': usedBy,
        'created_at': createdAt,
      };
}
