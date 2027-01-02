import '../../models/content.dart';
import '../../models/enums.dart';
import '../../models/knowledge_entry.dart';
import '../../models/progress.dart';
import '../../models/study.dart';
import 'knowledge_repository.dart';
import 'progress_repository.dart';
import 'quiz_repository.dart';
import 'study_repository.dart';
import 'theme_path_repository.dart';

/// Tout ce que l'accueil affiche, lu en une fois.
class StudyDashboard {
  const StudyDashboard({
    required this.log,
    required this.themes,
    required this.completion,
    this.quizTheme,
    this.quizCount = 0,
    this.flashcard,
    this.course,
  });

  static const int dailyQuestions = 10;

  final StudyLog log;
  final List<CategoryProgress> themes;

  /// Part du programme déjà faite, de 0 à 1.
  final double completion;
  final Category? quizTheme;
  final int quizCount;
  final Flashcard? flashcard;
  final KnowledgeEntry? course;

  /// Thèmes déjà travaillés sous le seuil, du plus faible au moins faible.
  List<CategoryProgress> get weak => themes
      .where((t) => t.questionsAnswered > 0 && t.successRate < kWeakRate)
      .toList()
    ..sort((a, b) => a.successRate.compareTo(b.successRate));

  int get startedThemes => themes.where((t) => t.questionsAnswered > 0).length;

  static Future<StudyDashboard> load({
    required String userId,
    required Cycle cycle,
    required ConcoursType? concoursType,
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    final study = StudyRepository();
    final quiz = QuizRepository();
    final log = await study.load(userId);
    final themes =
        await ProgressRepository().progressForUser(userId, cycle: cycle);
    final categories = await quiz.categoriesForCycle(cycle);
    final counts =
        await quiz.questionCounts(concoursType: concoursType?.code ?? 'TOUS');
    // Rien de fermé dans le programme du jour.
    final cards = (await quiz.flashcardsForCycle(cycle))
        .where((card) => !card.closed)
        .toList();
    final courses = (await KnowledgeRepository().search())
        .where((entry) => entry.id != null && !entry.closed)
        .toList();

    final saved = log.plan?.date == dayKey(today) ? log.plan : null;
    T? find<T>(Iterable<T> items, bool Function(T) test) =>
        items.where(test).firstOrNull;

    // Le programme reste le même toute la journée. Un contenu retiré ou un
    // changement de concours fait choisir un autre contenu.
    final theme = find(categories,
            (c) => c.id == saved?.themeId && (counts[c.id] ?? 0) > 0) ??
        find(
            categories,
            (c) =>
                c.id ==
                pickTheme([
                  for (final t in themes)
                    (
                      id: t.categoryId,
                      available: counts[t.categoryId] ?? 0,
                      answered: t.questionsAnswered,
                      rate: t.successRate,
                      lastPracticed: t.lastPracticedAt,
                    ),
                ]));
    final card = find(cards, (c) => c.id == saved?.flashcardId) ??
        find(cards,
            (c) => c.id == pickDaily([for (final c in cards) c.id], today));
    final course = find(courses, (c) => c.id == saved?.courseId) ??
        find(courses,
            (c) => c.id == pickDaily([for (final c in courses) c.id!], today));

    if (saved == null ||
        saved.themeId != theme?.id ||
        saved.flashcardId != card?.id ||
        saved.courseId != course?.id) {
      await study.savePlan(
        userId,
        StudyPlan(
          date: dayKey(today),
          themeId: theme?.id,
          flashcardId: card?.id,
          courseId: course?.id,
        ),
      );
    }
    final available = counts[theme?.id] ?? 0;
    return StudyDashboard(
      log: log,
      themes: themes,
      completion: await ThemePathRepository()
          .completion(userId: userId, cycle: cycle, concoursType: concoursType),
      quizTheme: theme,
      quizCount: available < dailyQuestions ? available : dailyQuestions,
      flashcard: card,
      course: course,
    );
  }
}
