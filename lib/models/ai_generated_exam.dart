/// Sujet inédit généré par l'IA et sauvegardé par le candidat.
class AiGeneratedExam {
  final String id;
  final String userId;
  final String cycle;
  final String concoursType;
  final String subject; // matière ou « Sujet complet »
  final String title;
  final String statement;
  final String correction;
  final DateTime createdAt;

  const AiGeneratedExam({
    required this.id,
    required this.userId,
    required this.cycle,
    required this.concoursType,
    required this.subject,
    required this.title,
    required this.statement,
    required this.correction,
    required this.createdAt,
  });

  factory AiGeneratedExam.fromMap(Map<String, Object?> m) => AiGeneratedExam(
        id: m['id'] as String,
        userId: (m['user_id'] as String?) ?? '',
        cycle: (m['cycle'] as String?) ?? 'OFFICIER',
        concoursType: (m['concours_type'] as String?) ?? 'TOUS',
        subject: (m['subject'] as String?) ?? '',
        title: (m['title'] as String?) ?? '',
        statement: (m['statement'] as String?) ?? '',
        correction: (m['correction'] as String?) ?? '',
        createdAt: DateTime.tryParse((m['created_at'] as String?) ?? '') ??
            DateTime.now(),
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'user_id': userId,
        'cycle': cycle,
        'concours_type': concoursType,
        'subject': subject,
        'title': title,
        'statement': statement,
        'correction': correction,
        'created_at': createdAt.toIso8601String(),
      };
}
