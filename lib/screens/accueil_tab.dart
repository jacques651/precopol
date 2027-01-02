import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../widgets/premium_space.dart';
import '../widgets/pill_tabs.dart';
import '../data/repositories/study_dashboard.dart';
import '../data/repositories/study_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../navigation/library_fact.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/ads_card.dart';
import '../widgets/exam_date.dart';
import '../widgets/horizon.dart';
import '../widgets/menu_cards.dart';
import '../widgets/page_body.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import 'flashcards_screen.dart';
import 'knowledge_entry_detail_screen.dart';
import 'quiz_screen.dart';
import 'theme_screen.dart';

/// Accueil du candidat, sous l'horizon : tout ce qu'il peut faire, le programme
/// du jour et où il en est.
class AccueilTab extends StatefulWidget {
  const AccueilTab({super.key});

  @override
  State<AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<AccueilTab>
    with ReloadOnNav<AccueilTab, StudyDashboard> {
  @override
  Future<StudyDashboard> fetch(AppState state) async {
    final data = await StudyDashboard.load(
      userId: state.user!.id,
      cycle: state.cycle ?? Cycle.officier,
      concoursType: state.concoursType,
    );
    final result = data.log.results.firstOrNull;
    final weak = data.weak.firstOrNull;
    if (mounted) {
      ShellNav.instance.facts.value = {
        ...ShellNav.instance.facts.value,
        if (data.completion > 0)
          'cours': MenuFact(
              text: '${(data.completion * 100).round()} % du programme fait'),
        if (result != null)
          'quiz': MenuFact(
              text: 'Dernier résultat : ${result.correct} sur ${result.total}.'
                  '${weak == null ? '' : ' À revoir : ${weak.categoryName}.'}'),
      };
    }
    unawaited(refreshLibraryFact(UserRole.candidat));
    return data;
  }

  /// Espace affiché : gratuit, ou Premium.
  bool _premium = false;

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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final content = data;
    final name = state.userName?.trim() ?? '';
    return SkyPage(
      title: 'Bonjour ${name.isEmpty ? 'Candidat' : name}',
      ratio: content?.completion ?? 0,
      ratioLabel:
          'Programme fait à ${((content?.completion ?? 0) * 100).round()} %',
      trailing: _countdown,
      child: ListView(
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
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PillTabs(
                          labels: const ['Espace gratuit', 'Espace Premium'],
                          index: _premium ? 1 : 0,
                          onSelected: (i) => setState(() => _premium = i == 1),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_premium)
                        const PremiumSpace()
                      else ...[
                        const MenuCards(role: UserRole.candidat),
                        const SizedBox(height: 16),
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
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
                        _trainerNotification(state),
                        const AdsCard(),
                      ],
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

  Future<void> _editDate(DateTime? date) async {
    final user = context.read<AppState>().user;
    if (user == null) return;
    if (await editExamDate(context, user.id, date) && mounted) await reload();
  }

  /// Le concours préparé, et le temps qu'il reste si la date est connue.
  Widget _countdown(bool wide) {
    final log = data?.log;
    if (log == null) return const SizedBox.shrink();
    final cycle = context.watch<AppState>().cycle ?? Cycle.officier;
    final date = log.examDate;
    final days = date == null ? null : daysBetween(DateTime.now(), date);
    final counting = days != null && days > 0;
    final label = days == null
        ? 'Ajouter la date du concours'
        : days == 0
            ? 'C\'est aujourd\'hui. Bon courage !'
            : 'Changer la date du concours';
    final exam = Text('Concours : ${cycle.label}',
        style: const TextStyle(color: AppTheme.frameText, fontSize: 14));
    return Semantics(
      button: true,
      label: counting
          ? '$days jour${days > 1 ? 's' : ''} avant le concours. '
              'Changer la date'
          : label,
      excludeSemantics: true,
      onTap: () => _editDate(date),
      child: InkWell(
        onTap: () => _editDate(date),
        child: Column(
          crossAxisAlignment:
              wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (counting)
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('$days',
                      style: const TextStyle(
                          color: AppTheme.onFill,
                          fontSize: 36,
                          height: 1.1,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1.2)),
                  const SizedBox(width: 8),
                  Text('jour${days > 1 ? 's' : ''} avant le concours',
                      style: const TextStyle(
                          color: AppTheme.onFill, fontSize: 16)),
                ],
              ),
            exam,
            if (!counting) ...[
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(
                      color: AppTheme.frameAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
            ],
          ],
        ),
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
