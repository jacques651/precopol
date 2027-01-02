import '../../models/content.dart';
import '../../models/enums.dart';
import '../../models/theme_path.dart';
import 'knowledge_repository.dart';
import 'knowledge_taxonomy_repository.dart';
import 'quiz_repository.dart';
import 'study_repository.dart';

typedef SubjectPaths = ({Subject subject, List<ThemePath> themes});

/// Les thèmes du concours, rangés par matière.
class ThemePathRepository {
  /// Part du programme déjà faite, de 0 à 1.
  Future<double> completion({
    required String userId,
    required Cycle cycle,
    required ConcoursType? concoursType,
  }) async {
    var total = 0, done = 0;
    for (final group in await load(
        userId: userId, cycle: cycle, concoursType: concoursType)) {
      for (final path in group.themes) {
        total += path.steps.length;
        done += path.done;
      }
    }
    return total == 0 ? 0 : done / total;
  }

  Future<List<SubjectPaths>> load({
    required String userId,
    required Cycle cycle,
    required ConcoursType? concoursType,
  }) async {
    final quiz = QuizRepository();
    final log = await StudyRepository().load(userId);
    final subjects = await quiz.allSubjects();
    final themes = await quiz.categoriesForCycle(cycle);
    final counts =
        await quiz.questionCounts(concoursType: concoursType?.code ?? 'TOUS');
    // L'avancement ne compte que ce que la personne peut ouvrir.
    final cards = (await quiz.flashcardsForCycle(cycle))
        .where((card) => !card.closed)
        .toList();
    final entries = (await KnowledgeRepository().search())
        .where((entry) => !entry.closed)
        .toList();
    final sections = await KnowledgeTaxonomyRepository().getAll();
    return [
      for (final subject in subjects)
        if (themes.any((theme) => theme.subjectId == subject.id))
          (
            subject: subject,
            themes: [
              for (final theme in themes)
                if (theme.subjectId == subject.id)
                  ThemePath.build(
                    theme: theme,
                    courses: coursesForTheme(theme, entries, sections),
                    flashcards: cards,
                    questions: counts[theme.id] ?? 0,
                    log: log,
                  ),
            ],
          ),
    ];
  }
}
