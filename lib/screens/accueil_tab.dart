import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/study_dashboard.dart';
import '../data/repositories/study_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/ads_card.dart';
import '../widgets/exam_date.dart';
import '../widgets/horizon.dart';
import '../widgets/page_body.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import 'flashcards_screen.dart';
import 'knowledge_entry_detail_screen.dart';
import 'quiz_screen.dart';
import 'theme_screen.dart';

/// Accueil du candidat, sous l'horizon : le programme du jour, où il en est et
/// tout ce qu'il peut faire.
class AccueilTab extends StatefulWidget {
  const AccueilTab({super.key});

  @override
  State<AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<AccueilTab>
    with ReloadOnNav<AccueilTab, StudyDashboard> {
  @override
  Future<StudyDashboard> fetch(AppState state) => StudyDashboard.load(
        userId: state.user!.id,
        cycle: state.cycle ?? Cycle.officier,
        concoursType: state.concoursType,
      );

  void _open(String id, String label, Widget Function(BuildContext) builder) =>
      ShellNav.instance.open(
        NavItem(
          id: id,
          icon: Icons.today_outlined,
          label: label,
          subtitle: '',
          builder: builder,
        ),
        section: 0,
      );

  Future<void> _markRead(BuildContext page, String activity) async {
    final navigator = Navigator.of(page);
    final user = context.read<AppState>().user;
    if (user == null) return;
    try {
      await StudyRepository().record(user.id, activity);
    } catch (error, stackTrace) {
      logRecoverableError('accueil_tab', error, stackTrace);
    }
    if (page.mounted) navigator.pop();
  }

  List<_Task> _tasks(StudyDashboard data) {
    final today = DateTime.now();
    final card = data.flashcard;
    final theme = data.quizTheme;
    final course = data.course;
    final n = data.quizCount;
    return [
      if (card != null)
        _Task(
          title: 'Revoir une fiche',
          subtitle: card.title,
          done: data.log.isDone(StudyLog.flashcard(card.id), today),
          open: () => _open(
            'fiche-du-jour',
            'Fiche du jour',
            (_) => Builder(
              builder: (page) => FlashcardsScreen(
                only: card.id,
                onRead: () => _markRead(page, StudyLog.flashcard(card.id)),
              ),
            ),
          ),
        ),
      if (theme != null)
        _Task(
          title: 'Répondre à $n question${n > 1 ? 's' : ''}',
          subtitle: theme.name,
          done: data.log.isDone(StudyLog.quiz(theme.id), today),
          open: () => _openQuiz(data),
        ),
      if (course != null)
        _Task(
          title: 'Lire un cours',
          subtitle: course.title,
          done: data.log.isDone(StudyLog.course(course.id!), today),
          open: () => _open(
            'cours-du-jour',
            'Cours du jour',
            (_) => Builder(
              builder: (page) => KnowledgeEntryDetailScreen(
                entry: course,
                onRead: () => _markRead(page, StudyLog.course(course.id!)),
              ),
            ),
          ),
        ),
    ];
  }

  void _openQuiz(StudyDashboard data) => _open(
        'quiz-du-jour',
        'Quiz du jour',
        (_) => QuizScreen(category: data.quizTheme!, count: data.quizCount),
      );

  void _openSection(int section, String id) => ShellNav.instance.open(
      candidateSections[section].items.firstWhere((item) => item.id == id),
      section: section);

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final content = data;
    return Scaffold(
      appBar: AppBar(title: const Text('Accueil')),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          PageBody(
            maxWidth: 1240,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 760;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (content != null)
                        wide
                            ? IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(flex: 8, child: _today(content)),
                                    const SizedBox(width: 16),
                                    Expanded(
                                        flex: 5, child: _standing(content)),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _today(content),
                                  const SizedBox(height: 14),
                                  _standing(content),
                                ],
                              )
                      else if (failed)
                        LoadError(onRetry: reload)
                      else if (state.user != null)
                        const Center(child: CircularProgressIndicator()),
                      SizedBox(height: wide ? 14 : 24),
                      const _Title('Que voulez-vous faire ?'),
                      const SizedBox(height: 10),
                      _actions(constraints.maxWidth),
                      _trainerNotification(state),
                      const AdsCard(),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panel(Widget child) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: child),
      );

  /// Les étapes du jour. La prochaine à faire porte le bouton.
  Widget _today(StudyDashboard data) {
    final tasks = _tasks(data);
    final done = tasks.where((task) => task.done).length;
    final next = tasks.indexWhere((task) => !task.done);
    return _panel(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: _Title('Votre programme du jour')),
            if (tasks.isNotEmpty)
              Text('$done sur ${tasks.length}',
                  style: TextStyle(color: AppTheme.muted)),
          ],
        ),
        const SizedBox(height: 8),
        if (tasks.isEmpty)
          Text('Aucun contenu n\'est encore disponible pour votre concours.',
              style: TextStyle(color: AppTheme.muted, height: 1.4)),
        for (final (i, task) in tasks.indexed) ...[
          const Divider(height: 1),
          _step(task, i + 1,
              button:
                  i == next ? (done == 0 ? 'Commencer' : 'Continuer') : null),
        ],
        if (tasks.isNotEmpty && next < 0) ...[
          const Divider(height: 1),
          const SizedBox(height: 8),
          Text('C\'est fait. À demain !',
              style: TextStyle(
                  color: AppTheme.success, fontWeight: FontWeight.w600)),
        ],
      ],
    ));
  }

  Widget _step(_Task task, int number, {String? button}) => InkWell(
        onTap: task.open,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: task.done ? AppTheme.fill : null,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: task.done ? AppTheme.fill : AppTheme.sunRing,
                      width: 1.5),
                ),
                child: task.done
                    ? const Icon(Icons.check, size: 18, color: AppTheme.onFill)
                    : Text('$number',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                            color: AppTheme.ink, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title,
                        style: TextStyle(
                            fontSize: 15,
                            color: AppTheme.ink,
                            fontWeight: FontWeight.w600)),
                    Text(task.subtitle,
                        style: TextStyle(color: AppTheme.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (button != null)
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 20)),
                  onPressed: task.open,
                  child: Text(button),
                )
              else if (task.done)
                Text('Fait', style: TextStyle(color: AppTheme.muted))
              else
                Icon(Icons.chevron_right, color: AppTheme.muted),
            ],
          ),
        ),
      );

  /// Uniquement des résultats réels : un débutant voit une explication.
  Widget _standing(StudyDashboard data) {
    final log = data.log;
    final result = log.results.firstOrNull;
    final weak = data.weak.firstOrNull;
    final started = log.days.isNotEmpty || result != null;
    return _panel(Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Où vous en êtes'),
        const SizedBox(height: 10),
        if (!started)
          Text(
              'Rien encore : c\'est normal, vous débutez. Terminez une étape '
              'et vos résultats s\'afficheront ici.',
              style: TextStyle(color: AppTheme.muted, height: 1.4))
        else ...[
          RateBar(label: 'Programme du concours', rate: data.completion * 100),
          if (result != null)
            _fact('Dernier résultat', '${result.correct} sur ${result.total}'),
          if (weak != null)
            _fact('À revoir', weak.categoryName,
                onTap: () => _open('theme-a-revoir', weak.categoryName,
                    (_) => ThemeScreen(themeId: weak.categoryId))),
        ],
        const SizedBox(height: 12),
        _Week(log: log),
      ],
    ));
  }

  Widget _fact(String label, String value, {VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Text(label, style: TextStyle(color: AppTheme.ink)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(value,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: onTap == null ? AppTheme.ink : AppTheme.accent,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );

  Widget _actions(double width) {
    final nav = ShellNav.instance;
    final actions = [
      _Action(Icons.menu_book_outlined, 'Lire les cours', 'Classés par matière',
          () => _openSection(1, 'cours')),
      _Action(Icons.quiz_outlined, 'Faire un quiz', 'Réponses expliquées',
          () => _openSection(2, 'quiz')),
      _Action(Icons.timer_outlined, 'Passer un examen', 'Blanc et chronométré',
          () => _openSection(2, 'examens')),
      _Action(Icons.folder_open_outlined, 'Voir les annales',
          'Sujets et corrigés', () => _openSection(2, 'annales')),
      _Action(Icons.school_outlined, 'Suivre une formation',
          'Avec un formateur', () => nav.selectSection(3)),
      _Action(Icons.forum_outlined, 'Poser une question', 'Sur le forum',
          () => nav.selectSection(4)),
    ];
    final columns = width >= 1040
        ? 6
        : width >= 560
            ? 3
            : 2;
    return Column(
      children: [
        for (var row = 0; row < actions.length; row += columns)
          Padding(
            padding: EdgeInsets.only(top: row == 0 ? 0 : 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = row; i < row + columns; i++) ...[
                    if (i > row) const SizedBox(width: 12),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _trainerNotification(AppState state) {
    final user = state.user;
    // Avec un serveur, l'espace s'ouvre depuis « Mon profil ».
    if (user == null || state.hasServer) return const SizedBox.shrink();
    return FutureBuilder<TrainerApplication?>(
      future: TrainerApplicationRepository().latest(user.id),
      builder: (context, snapshot) {
        final application = snapshot.data;
        final approved =
            application?.status == 'APPROVED' && application?.code != null;
        if (!approved) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => state.enterFormateur(
              name: application!.name,
              code: application.code!,
            ),
            child: const Text('Ouvrir votre espace formateur'),
          ),
        );
      },
    );
  }
}

class _Task {
  const _Task({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.open,
  });

  final String title;
  final String subtitle;
  final bool done;
  final VoidCallback open;
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text,
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2,
                color: AppTheme.ink)),
      );
}

/// Une chose que le candidat peut faire.
class _Action extends StatelessWidget {
  const _Action(this.icon, this.title, this.detail, this.onTap);

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 24, color: AppTheme.accent),
                const SizedBox(height: 6),
                Text(title,
                    style: TextStyle(
                        fontSize: 14.5,
                        letterSpacing: 0,
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w600)),
                Text(detail,
                    style: TextStyle(
                        fontSize: 13, letterSpacing: 0, color: AppTheme.muted)),
              ],
            ),
          ),
        ),
      );
}

/// La semaine : un disque plein par jour de révision.
class _Week extends StatelessWidget {
  const _Week({required this.log});

  final StudyLog log;

  static const _letters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final streak = log.streak(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            streak == 0
                ? 'Votre semaine'
                : '$streak jour${streak > 1 ? 's' : ''} de suite',
            style: TextStyle(fontSize: 14, color: AppTheme.muted)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 1; i <= 7; i++)
                _day(DateTime(
                    today.year, today.month, today.day - today.weekday + i)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _day(DateTime day) {
    final done = log.studiedOn(day);
    return Semantics(
      label: '${longDate(day)} : ${done ? 'révisé' : 'non révisé'}',
      excludeSemantics: true,
      child: Column(
        children: [
          SunDisc(value: done ? 1 : 0, size: 22),
          const SizedBox(height: 6),
          Text(_letters[day.weekday - 1],
              style: TextStyle(fontSize: 12, color: AppTheme.muted)),
        ],
      ),
    );
  }
}
