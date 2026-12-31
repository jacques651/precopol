import 'content.dart';
import 'knowledge_entry.dart';
import 'knowledge_taxonomy.dart';
import 'study.dart';

enum StepKind { course, flashcard, quiz, test }

/// Une étape d'un thème.
class ThemeStep {
  const ThemeStep({
    required this.kind,
    required this.title,
    required this.detail,
    required this.done,
    this.course,
    this.flashcard,
  });

  final StepKind kind;
  final String title;
  final String detail;
  final bool done;
  final KnowledgeEntry? course;
  final Flashcard? flashcard;
}

/// Parcours d'un thème : lire, revoir, s'entraîner, puis réussir le test.
class ThemePath {
  const ThemePath({
    required this.theme,
    required this.steps,
    required this.questions,
    required this.moreCourses,
  });

  final Category theme;
  final List<ThemeStep> steps;
  final int questions;

  /// Cours du thème qui ne figurent pas dans les étapes.
  final int moreCourses;

  static const int maxCourses = 5;

  int get done => steps.where((step) => step.done).length;
  double get ratio => steps.isEmpty ? 0 : done / steps.length;
  ThemeStep? get next => steps.where((step) => !step.done).firstOrNull;

  static ThemePath build({
    required Category theme,
    required List<KnowledgeEntry> courses,
    required List<Flashcard> flashcards,
    required int questions,
    required StudyLog log,
  }) {
    final cards = flashcards.where((card) => card.categoryId == theme.id);
    final asked = questions < 10 ? questions : 10;
    final tested = questions < kTestQuestions ? questions : kTestQuestions;
    return ThemePath(
      theme: theme,
      questions: questions,
      moreCourses:
          courses.length > maxCourses ? courses.length - maxCourses : 0,
      steps: [
        for (final course in courses.take(maxCourses))
          ThemeStep(
            kind: StepKind.course,
            title: 'Lire le cours',
            detail: course.title,
            done: log.wasDone(StudyLog.course(course.id!)),
            course: course,
          ),
        for (final card in cards)
          ThemeStep(
            kind: StepKind.flashcard,
            title: 'Revoir la fiche',
            detail: card.title,
            done: log.wasDone(StudyLog.flashcard(card.id)),
            flashcard: card,
          ),
        if (questions > 0)
          ThemeStep(
            kind: StepKind.quiz,
            title: 'S\'entraîner',
            detail: '$asked question${asked > 1 ? 's' : ''} '
                'corrigée${asked > 1 ? 's' : ''}',
            done: log.wasDone(StudyLog.quiz(theme.id)),
          ),
        if (questions >= kTestMinQuestions)
          ThemeStep(
            kind: StepKind.test,
            title: 'Réussir le test du thème',
            detail: '$tested questions · '
                '${(tested * kTestPassRate / 100).ceil()} sur $tested '
                'pour valider',
            done: log.wasDone(StudyLog.test(theme.id)),
          ),
      ],
    );
  }
}

/// Un document appartient à un thème quand son dossier, ou le pôle qui contient
/// ce dossier, porte le nom du thème (sans tenir compte des accents).
List<KnowledgeEntry> coursesForTheme(
  Category theme,
  Iterable<KnowledgeEntry> entries,
  Iterable<KnowledgeSection> sections,
) {
  final name = _plain(theme.name);
  final folders = {
    for (final section in sections)
      for (final folder in section.folders)
        if (_plain(section.name) == name || _plain(folder.label) == name)
          folder.id,
  };
  return entries
      .where((entry) =>
          entry.id != null &&
          (folders.contains(entry.rubrique) || _plain(entry.rubrique) == name))
      .toList();
}

String _plain(String text) {
  const from = 'àâäéèêëîïôöùûüç';
  const to = 'aaaeeeeiioouuuc';
  final buffer = StringBuffer();
  for (final letter in text.toLowerCase().split('')) {
    final i = from.indexOf(letter);
    buffer.write(i < 0 ? letter : to[i]);
  }
  return buffer
      .toString()
      .replaceAll('&', ' et ')
      .replaceAll(RegExp('[^a-z0-9]+'), ' ')
      .trim();
}
