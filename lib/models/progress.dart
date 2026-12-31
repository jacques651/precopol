/// Suivi de progression par thème (agrégat de la table user_progress).
class CategoryProgress {
  final int categoryId;
  final String categoryName;
  final int questionsAnswered;
  final int correctAnswers;
  final String? lastPracticedAt;

  const CategoryProgress({
    required this.categoryId,
    required this.categoryName,
    required this.questionsAnswered,
    required this.correctAnswers,
    this.lastPracticedAt,
  });

  double get successRate =>
      questionsAnswered == 0 ? 0 : correctAnswers / questionsAnswered * 100;

  factory CategoryProgress.fromMap(Map<String, Object?> m) => CategoryProgress(
        categoryId: m['category_id'] as int,
        categoryName: (m['name'] as String?) ?? 'Thème',
        questionsAnswered: (m['questions_answered'] as int?) ?? 0,
        correctAnswers: (m['correct_answers'] as int?) ?? 0,
        lastPracticedAt: m['last_practiced_at'] as String?,
      );
}
