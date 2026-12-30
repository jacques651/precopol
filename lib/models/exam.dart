/// Modèles liés au simulateur d'examen blanc.
///
/// Correctif clé du cahier des charges : une [ExamSession] regroupe plusieurs
/// [ExamResult] (une ligne par épreuve), ce qui permet d'appliquer la note
/// éliminatoire globale (< 07/20 à l'une des épreuves).
library;

/// Seuil réglementaire de la note éliminatoire (sur 20).
const double kEliminatoryThreshold = 7.0;

class ExamResult {
  final String id;
  final String sessionId;
  final int subjectId;
  final String subjectTitle;
  final double score; // sur 20
  final int coefficient;

  const ExamResult({
    required this.id,
    required this.sessionId,
    required this.subjectId,
    required this.subjectTitle,
    required this.score,
    required this.coefficient,
  });

  bool get isEliminatory => score < kEliminatoryThreshold;
}

class ExamSession {
  final String id;
  final String userId;
  final String cycle;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final List<ExamResult> results;

  const ExamSession({
    required this.id,
    required this.userId,
    required this.cycle,
    required this.startedAt,
    this.finishedAt,
    this.results = const [],
  });

  /// Moyenne pondérée par les coefficients (sur 20).
  double get globalScore {
    if (results.isEmpty) return 0;
    final totalCoef = results.fold<int>(0, (s, r) => s + r.coefficient);
    if (totalCoef == 0) return 0;
    final weighted =
        results.fold<double>(0, (s, r) => s + r.score * r.coefficient);
    return weighted / totalCoef;
  }

  bool get isEliminated => results.any((r) => r.isEliminatory);

  String get mention => isEliminated
      ? 'Recalé — Note éliminatoire (< 07/20)'
      : (globalScore >= 10 ? 'Admissible' : 'Non admissible');
}
