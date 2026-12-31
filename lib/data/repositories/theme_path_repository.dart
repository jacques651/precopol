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
    final cards = await quiz.flashcardsForCycle(cycle);
    final entries = await KnowledgeRepository().search();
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
