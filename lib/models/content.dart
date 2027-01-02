/// Modèles de contenu pédagogique (matières, thèmes, questions, fiches).
library;

class Subject {
  final int id;
  final String title;
  final int coefficient;
  final int durationMins;

  const Subject({
    required this.id,
    required this.title,
    required this.coefficient,
    required this.durationMins,
  });

  factory Subject.fromMap(Map<String, Object?> m) => Subject(
        id: m['id'] as int,
        title: m['title'] as String,
        coefficient: m['coefficient'] as int,
        durationMins: m['duration_mins'] as int,
      );
}

class Category {
  final int id;
  final int subjectId;
  final String name;
  final String cycleRestrict; // 'OFFICIER' | 'COMMISSAIRE' | 'TOUS'

  const Category({
    required this.id,
    required this.subjectId,
    required this.name,
    required this.cycleRestrict,
  });

  @override
  bool operator ==(Object other) => other is Category && other.id == id;
  @override
  int get hashCode => id.hashCode;

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int,
        subjectId: m['subject_id'] as int,
        name: m['name'] as String,
        cycleRestrict: m['cycle_restrict'] as String,
      );
}

class AnswerOption {
  final int id;
  final int questionId;
  final String text;
  final bool isCorrect;

  const AnswerOption({
    required this.id,
    required this.questionId,
    required this.text,
    required this.isCorrect,
  });

  factory AnswerOption.fromMap(Map<String, Object?> m) => AnswerOption(
        id: m['id'] as int,
        questionId: m['question_id'] as int,
        text: m['option_text'] as String,
        isCorrect: (m['is_correct'] as int) == 1,
      );
}

class Question {
  final int id;
  final int categoryId;
  final String text;
  final String explanation; // note explicative + article de loi
  final int difficulty;
  final bool isDraft;
  final String concoursType;
  final List<AnswerOption> options;

  /// Réservée aux abonnés Premium.
  final bool isPremium;

  const Question({
    required this.id,
    required this.categoryId,
    required this.text,
    required this.explanation,
    required this.difficulty,
    this.isDraft = false,
    this.concoursType = 'TOUS',
    this.options = const [],
    this.isPremium = false,
  });

  factory Question.fromMap(
    Map<String, Object?> m, {
    List<AnswerOption> options = const [],
  }) =>
      Question(
        id: m['id'] as int,
        categoryId: m['category_id'] as int,
        text: m['question_text'] as String,
        explanation: m['explanation'] as String,
        difficulty: m['difficulty'] as int,
        isDraft: ((m['is_draft'] as int?) ?? 0) == 1,
        concoursType: (m['concours_type'] as String?) ?? 'TOUS',
        options: options,
        isPremium: m['is_premium'] == 1,
      );

  Question copyWith({List<AnswerOption>? options}) => Question(
        id: id,
        categoryId: categoryId,
        text: text,
        explanation: explanation,
        difficulty: difficulty,
        isDraft: isDraft,
        concoursType: concoursType,
        options: options ?? this.options,
        isPremium: isPremium,
      );

  int get correctIndex => options.indexWhere((o) => o.isCorrect);
}

class Flashcard {
  final int id;
  final int categoryId;
  final String cycleRestrict;
  final String title;
  final String content;
  final String? articleRef;

  /// Réservée aux abonnés Premium.
  final bool isPremium;

  /// Réservée, et la personne n'y a pas droit : [content] est vide.
  final bool closed;

  const Flashcard({
    required this.id,
    required this.categoryId,
    required this.cycleRestrict,
    required this.title,
    required this.content,
    this.articleRef,
    this.isPremium = false,
    this.closed = false,
  });

  /// [open] : la personne lit les contenus Premium.
  factory Flashcard.fromMap(Map<String, Object?> m, {bool open = true}) {
    final closed = m['premium_locked'] == 1 || (m['is_premium'] == 1 && !open);
    return Flashcard(
      id: m['id'] as int,
      categoryId: m['category_id'] as int,
      cycleRestrict: m['cycle_restrict'] as String,
      title: m['title'] as String,
      content: closed ? '' : m['content'] as String,
      articleRef: m['article_ref'] as String?,
      isPremium: m['is_premium'] == 1,
      closed: closed,
    );
  }
}
