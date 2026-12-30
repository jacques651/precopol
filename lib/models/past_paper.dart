/// Ancien sujet (annale) et son corrigé.
///
/// Peut être un texte (statement/correction) et/ou un document PDF joint
/// ([filePath]) que l'on peut « Voir » ou « Télécharger ».
class PastPaper {
  final int? id;
  final int year;
  final String title;
  final String cycleRestrict; // OFFICIER | COMMISSAIRE | TOUS
  final String? subject;
  final String statement;
  final String correction;
  final String? filePath;
  final String? fileName;
  final String concoursType;

  const PastPaper({
    this.id,
    required this.year,
    required this.title,
    required this.cycleRestrict,
    this.subject,
    this.statement = '',
    this.correction = '',
    this.filePath,
    this.fileName,
    this.concoursType = 'TOUS',
  });

  factory PastPaper.fromMap(Map<String, Object?> m) => PastPaper(
        id: m['id'] as int?,
        year: (m['year'] as int?) ?? 0,
        title: (m['title'] as String?) ?? '',
        cycleRestrict: (m['cycle_restrict'] as String?) ?? 'TOUS',
        subject: m['subject'] as String?,
        statement: (m['statement'] as String?) ?? '',
        correction: (m['correction'] as String?) ?? '',
        filePath: m['file_path'] as String?,
        fileName: m['file_name'] as String?,
        concoursType: (m['concours_type'] as String?) ?? 'TOUS',
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'year': year,
        'title': title,
        'cycle_restrict': cycleRestrict,
        'subject': subject,
        'statement': statement,
        'correction': correction,
        'file_path': filePath,
        'file_name': fileName,
        'concours_type': concoursType,
      };
}
