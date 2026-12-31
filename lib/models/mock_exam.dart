/// Épreuve de concours blanc
/// (composition chronométrée + corrigé).
library;

class MockExam {
  final int? id;

  /// OFFICIER | COMMISSAIRE
  final String cycle;

  /// Matière / sujet de l'épreuve.
  final String? subject;

  /// Rubrique de la banque de connaissances.
  ///
  /// Exemple :
  /// - Droit pénal
  /// - Procédure pénale
  /// - Police judiciaire
  /// - Culture générale
  final String? rubrique;

  final String title;

  /// Durée en minutes.
  final int durationMins;

  /// Énoncé de l'épreuve.
  final String statement;

  /// Corrigé de l'épreuve.
  final String correction;

  /// Document éventuellement joint.
  final String? filePath;
  final String? fileName;

  /// true = brouillon
  /// false = publiée
  final bool isDraft;

  /// PRO | DIRECT | TOUS
  final String concoursType;

  /// Partie réservée aux abonnés Premium.
  final bool isPremium;

  /// Le serveur n'a pas encore envoyé la partie réservée.
  final bool premiumLocked;

  const MockExam({
    this.id,
    required this.cycle,
    this.subject,
    this.rubrique,
    required this.title,
    this.durationMins = 120,
    required this.statement,
    this.correction = '',
    this.filePath,
    this.fileName,
    this.isDraft = false,
    this.concoursType = 'TOUS',
    this.isPremium = false,
    this.premiumLocked = false,
  });

  /// Normalise PRO / DIRECT / TOUS.
  static String normalizeConcoursType(String? value) {
    final v = (value ?? '').trim().toUpperCase();

    switch (v) {
      case 'PRO':
        return 'PRO';

      case 'DIRECT':
        return 'DIRECT';

      case 'TOUS':
      case '':
        return 'TOUS';

      default:
        return 'TOUS';
    }
  }

  factory MockExam.fromMap(Map<String, Object?> m) {
    final durationValue = m['duration_mins'];
    final draftValue = m['is_draft'];

    return MockExam(
      id: m['id'] is int ? m['id'] as int : int.tryParse('${m['id']}'),
      cycle: ((m['cycle'] as String?) ?? 'OFFICIER').trim(),
      subject: (m['subject'] as String?)?.trim(),
      rubrique: (m['rubrique'] as String?)?.trim(),
      title: ((m['title'] as String?) ?? '').trim(),
      durationMins: durationValue is int
          ? durationValue
          : int.tryParse('$durationValue') ?? 120,
      statement: (m['statement'] as String?) ?? '',
      correction: (m['correction'] as String?) ?? '',
      filePath: (m['file_path'] as String?)?.trim(),
      fileName: (m['file_name'] as String?)?.trim(),
      isDraft: draftValue == 1 || draftValue == true || draftValue == '1',
      concoursType: normalizeConcoursType(
        m['concours_type'] as String?,
      ),
      isPremium: m['is_premium'] == 1,
      premiumLocked: m['premium_locked'] == 1,
    );
  }

  Map<String, Object?> toMap({
    bool includeId = false,
    bool includeCreatedAt = false,
  }) {
    final map = <String, Object?>{
      'cycle': cycle.trim().toUpperCase(),
      'subject': subject?.trim(),
      'rubrique': rubrique?.trim(),
      'title': title.trim(),
      'duration_mins': durationMins,
      'statement': statement,
      'correction': correction,
      'file_path': filePath,
      'file_name': fileName,
      'is_draft': isDraft ? 1 : 0,
      'concours_type': normalizeConcoursType(
        concoursType,
      ),
      'is_premium': isPremium ? 1 : 0,
    };

    if (includeId && id != null) {
      map['id'] = id;
    }

    if (includeCreatedAt) {
      map['created_at'] = DateTime.now().toIso8601String();
    }

    return map;
  }
}
