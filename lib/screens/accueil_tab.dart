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

/// Accueil du candidat, sous l'horizon : une seule chose à faire, et la semaine.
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
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 700;
    return Scaffold(
      appBar: AppBar(title: const Text('Accueil')),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          PageBody(
            maxWidth: wide ? double.infinity : 1120,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  wide ? HorizonScaffold.wideInset(width) : 24, 32, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (content != null)
                    LayoutBuilder(
                      builder: (context, constraints) => constraints.maxWidth <
                              620
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _today(content),
                                const SizedBox(height: 40),
                                _Week(log: content.log),
                              ],
                            )
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _today(content)),
                                const SizedBox(width: 64),
                                SizedBox(
                                    width: 300, child: _Week(log: content.log)),
                              ],
                            ),
                    )
                  else if (failed)
                    LoadError(onRetry: reload)
                  else if (state.user != null)
                    const Center(child: CircularProgressIndicator()),
                  const SizedBox(height: 32),
                  _trainerNotification(state),
                  const AdsCard(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Une seule chose à la fois : la prochaine étape du programme du jour.
  Widget _today(StudyDashboard data) {
    final tasks = _tasks(data);
    final next = tasks.where((task) => !task.done).firstOrNull;
    final done = tasks.where((task) => task.done).length;
    final (label, title, detail) = tasks.isEmpty
        ? (
            'Aujourd\'hui',
            'Rien à faire pour le moment',
            'Aucun contenu n\'est encore disponible pour votre concours.'
          )
        : next == null
            ? (
                'Aujourd\'hui · $done sur ${tasks.length}',
                'C\'est fait. À demain !',
                'Le programme du jour est terminé.'
              )
            : (
                'Aujourd\'hui · $done sur ${tasks.length}',
                next.title,
                next.subtitle
              );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: AppTheme.muted)),
        const SizedBox(height: 8),
        Semantics(
          header: true,
          child: Text(title,
              style: TextStyle(
                  fontSize: 28,
                  height: 1.2,
                  letterSpacing: -.6,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.ink)),
        ),
        const SizedBox(height: 6),
        Text(detail,
            style: TextStyle(fontSize: 16, height: 1.4, color: AppTheme.muted)),
        if (tasks.isNotEmpty) ...[
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 32)),
            onPressed: next?.open ?? () => _openSection(2, 'quiz'),
            child: Text(next == null
                ? 'Faire un autre quiz'
                : done == 0
                    ? 'Commencer'
                    : 'Continuer'),
          ),
        ],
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
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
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
