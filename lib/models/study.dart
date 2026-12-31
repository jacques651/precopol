/// Suivi des révisions du candidat : programme du jour, série de jours et
/// derniers résultats. Calculs purs, sans base de données.
library;

/// Seuil sous lequel un thème est « à renforcer » (en %).
const double kWeakRate = 70;

/// Part de bonnes réponses qui valide le test d'un thème (14 sur 20).
const double kTestPassRate = 70;

/// Le test compte jusqu'à 20 questions. En dessous de 10, il ne prouverait
/// rien : il n'est pas proposé.
const int kTestQuestions = 20;
const int kTestMinQuestions = 10;

/// Clé d'un jour, au format AAAA-MM-JJ.
String dayKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Nombre de jours entre deux dates, sans tenir compte de l'heure.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// Résultat d'un quiz terminé.
class StudyResult {
  const StudyResult({
    required this.title,
    required this.correct,
    required this.total,
    required this.date,
  });

  final String title;
  final int correct;
  final int total;
  final String date;

  Map<String, Object?> toJson() =>
      {'title': title, 'correct': correct, 'total': total, 'date': date};

  static StudyResult fromJson(Map<String, Object?> json) => StudyResult(
        title: json['title'] as String,
        correct: json['correct'] as int,
        total: json['total'] as int,
        date: json['date'] as String,
      );
}

/// Ce qui est proposé pour une journée. Une valeur absente signifie qu'aucun
/// contenu de ce type n'existe pour ce concours.
class StudyPlan {
  const StudyPlan({
    required this.date,
    this.themeId,
    this.flashcardId,
    this.courseId,
  });

  final String date;
  final int? themeId;
  final int? flashcardId;
  final int? courseId;

  Map<String, Object?> toJson() => {
        'date': date,
        'theme': themeId,
        'fiche': flashcardId,
        'cours': courseId,
      };

  static StudyPlan fromJson(Map<String, Object?> json) => StudyPlan(
        date: json['date'] as String,
        themeId: json['theme'] as int?,
        flashcardId: json['fiche'] as int?,
        courseId: json['cours'] as int?,
      );
}

/// Carnet de révision d'un candidat.
class StudyLog {
  const StudyLog({
    this.examDate,
    this.days = const {},
    this.results = const [],
    this.plan,
    this.mistakes = const [],
  });

  /// Facultative : règle seulement le compte à rebours.
  final DateTime? examDate;

  /// Activités terminées, par jour.
  final Map<String, Set<String>> days;

  /// Du plus récent au plus ancien.
  final List<StudyResult> results;
  final StudyPlan? plan;

  /// Questions manquées et pas encore réussies, de la plus récente à la plus
  /// ancienne.
  final List<int> mistakes;

  static const _maxDays = 400;
  static const _maxMistakes = 200;
  static const _maxResults = 20;

  static const String exam = 'examen';
  static const String mixedQuiz = 'quiz';
  static const String review = 'erreurs';
  static String flashcard(int id) => 'fiche:$id';
  static String course(int id) => 'cours:$id';
  static String test(int themeId) => 'test:$themeId';
  static String quiz(int themeId) => 'quiz:$themeId';

  bool isDone(String activity, DateTime day) =>
      days[dayKey(day)]?.contains(activity) ?? false;

  /// Vrai si l'activité a déjà été terminée, quel que soit le jour.
  bool wasDone(String activity) =>
      days.values.any((done) => done.contains(activity));

  bool studiedOn(DateTime day) => days[dayKey(day)]?.isNotEmpty ?? false;

  /// Jours de révision d'affilée. Une série reste en cours tant que la journée
  /// d'aujourd'hui n'est pas terminée.
  int streak(DateTime today) {
    var offset = studiedOn(today) ? 0 : 1;
    var count = 0;
    while (studiedOn(DateTime(today.year, today.month, today.day - offset))) {
      count++;
      offset++;
    }
    return count;
  }

  StudyLog withExamDate(DateTime? date) => StudyLog(
      examDate: date,
      days: days,
      results: results,
      plan: plan,
      mistakes: mistakes);

  StudyLog withPlan(StudyPlan value) => StudyLog(
      examDate: examDate,
      days: days,
      results: results,
      plan: value,
      mistakes: mistakes);

  /// Une question réussie quitte la liste des erreurs, une question manquée y
  /// entre.
  StudyLog withAnswers(Map<int, bool> answers) => StudyLog(
        examDate: examDate,
        days: days,
        results: results,
        plan: plan,
        mistakes: [
          for (final entry in answers.entries)
            if (!entry.value) entry.key,
          ...mistakes.where((id) => !answers.containsKey(id)),
        ].take(_maxMistakes).toList(),
      );

  StudyLog withActivity(String activity, DateTime day, [StudyResult? result]) {
    final key = dayKey(day);
    return StudyLog(
      examDate: examDate,
      days: _recent({
        ...days,
        key: {...?days[key], activity},
      }),
      results:
          [if (result != null) result, ...results].take(_maxResults).toList(),
      plan: plan,
      mistakes: mistakes,
    );
  }

  /// Réunit deux carnets quand un profil local rejoint un compte.
  StudyLog merge(StudyLog other) => StudyLog(
        examDate: examDate ?? other.examDate,
        days: _recent({
          for (final key in {...days.keys, ...other.days.keys})
            key: {...?days[key], ...?other.days[key]},
        }),
        results: ([...results, ...other.results]
              ..sort((a, b) => b.date.compareTo(a.date)))
            .take(_maxResults)
            .toList(),
        plan: plan ?? other.plan,
        mistakes: {...mistakes, ...other.mistakes}.take(_maxMistakes).toList(),
      );

  static Map<String, Set<String>> _recent(Map<String, Set<String>> days) {
    final keys = days.keys.toList()..sort((a, b) => b.compareTo(a));
    return {for (final key in keys.take(_maxDays)) key: days[key]!};
  }

  Map<String, Object?> toJson() => {
        'exam': examDate == null ? null : dayKey(examDate!),
        'days': days.map((key, value) => MapEntry(key, value.toList())),
        'results': [for (final result in results) result.toJson()],
        'plan': plan?.toJson(),
        'erreurs': mistakes,
      };

  static StudyLog fromJson(Map<String, Object?> json) => StudyLog(
        examDate: DateTime.tryParse(json['exam'] as String? ?? ''),
        days: {
          for (final entry in (json['days'] as Map? ?? const {})
              .cast<String, List>()
              .entries)
            entry.key: entry.value.cast<String>().toSet(),
        },
        results: [
          for (final item in json['results'] as List? ?? const [])
            StudyResult.fromJson((item as Map).cast<String, Object?>()),
        ],
        plan: json['plan'] == null
            ? null
            : StudyPlan.fromJson((json['plan'] as Map).cast<String, Object?>()),
        mistakes: (json['erreurs'] as List? ?? const []).cast<int>().toList(),
      );
}

/// Un thème et les résultats du candidat, pour choisir le quiz du jour.
typedef ThemeStatus = ({
  int id,
  int available,
  int answered,
  double rate,
  String? lastPracticed,
});

/// Thème du quiz du jour : d'abord un thème à renforcer, puis un thème jamais
/// commencé, puis le plus ancien. À égalité, le moins récemment travaillé.
int? pickTheme(Iterable<ThemeStatus> themes) {
  int rank(ThemeStatus t) => t.answered == 0
      ? 1
      : t.rate < kWeakRate
          ? 0
          : 2;
  final open = themes.where((t) => t.available > 0).toList()
    ..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      final byDate = (a.lastPracticed ?? '').compareTo(b.lastPracticed ?? '');
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
  return open.isEmpty ? null : open.first.id;
}

/// Contenu proposé à tour de rôle, un par jour.
int? pickDaily(List<int> ids, DateTime day) =>
    ids.isEmpty ? null : ids[daysBetween(DateTime(2026), day) % ids.length];
