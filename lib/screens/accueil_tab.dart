import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/progress_sync.dart';
import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/study_dashboard.dart';
import '../data/repositories/study_repository.dart';
import '../data/repositories/theme_path_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../data/training_sync.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../models/theme_path.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/ads_card.dart';
import '../widgets/app_shell.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/weave.dart';
import 'flashcards_screen.dart';
import 'knowledge_entry_detail_screen.dart';
import 'quiz_screen.dart';

/// Accueil du candidat : le compte à rebours et ce qu'il y a à faire
/// aujourd'hui.
class AccueilTab extends StatefulWidget {
  const AccueilTab({super.key});

  @override
  State<AccueilTab> createState() => _AccueilTabState();
}

class _AccueilTabState extends State<AccueilTab> {
  StudyDashboard? _data;
  List<ThemePath> _paths = const [];
  List<CandidateTraining> _trainings = const [];
  bool _failed = false;
  String? _profile;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Autre candidat ou autre concours : le programme change.
    final state = context.watch<AppState>();
    final profile =
        '${state.user?.id}/${state.cycle?.code}/${state.concoursType?.code}';
    if (profile != _profile) {
      _profile = profile;
      _load();
    }
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_load);
    super.dispose();
  }

  /// Affiche d'abord ce qui est sur l'appareil, puis les nouveautés du serveur.
  Future<void> _load() async {
    await _read();
    final progress = await ProgressSync.instance.sync();
    final trainings = await TrainingSync.instance.pull();
    if ((progress || trainings) && mounted) await _read();
  }

  Future<void> _read() async {
    final state = context.read<AppState>();
    final user = state.user;
    if (user == null) return;
    final request = ++_request;
    try {
      final data = await StudyDashboard.load(
        userId: user.id,
        cycle: state.cycle ?? Cycle.officier,
        concoursType: state.concoursType,
      );
      final groups = await ThemePathRepository().load(
        userId: user.id,
        cycle: state.cycle ?? Cycle.officier,
        concoursType: state.concoursType,
      );
      final participant = state.hasServer
          ? state.account?.id
          : await SettingsRepository().get('participant_self_id');
      final trainings = participant == null
          ? const <CandidateTraining>[]
          : await CandidateTrainingRepository().allForParticipant(participant);
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _paths = [for (final group in groups) ...group.themes];
        _trainings = trainings;
        _failed = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('accueil_tab', error, stackTrace);
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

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
          motif: Motif.of(card.categoryId),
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
          motif: Motif.of(theme.id),
          title: 'Répondre à $n question${n > 1 ? 's' : ''}',
          subtitle: theme.name,
          done: data.log.isDone(StudyLog.quiz(theme.id), today),
          open: () => _openQuiz(data),
        ),
      if (course != null)
        _Task(
          motif: Motif.of(5),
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
    final name = state.userName?.trim() ?? '';
    final data = _data;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accueil'),
        actions: <Widget>[_trainerNotification(state)],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: <Widget>[
          _Hero(
            name: name,
            contest: state.cycle?.label ?? 'Concours à définir',
            examDate: data?.log.examDate,
            paths: _paths,
            onEdit: data == null
                ? null
                : () async {
                    if (await editExamDate(
                        context, state.user!.id, data.log.examDate)) {
                      await _load();
                    }
                  },
          ),
          PageBody(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 26, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data != null)
                    _content(data)
                  else if (_failed)
                    LoadError(onRetry: _load)
                  else if (state.user != null)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  const AdsCard(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(StudyDashboard data) {
    final main = <Widget>[_today(data), _weak(data)];
    final side = <Widget>[
      _WeekCloth(log: data.log),
      _results(data),
      if (_trainings.isNotEmpty) _training(_trainings.first),
    ];
    Widget column(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(bottom: 30), child: child),
          ],
        );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 760
          ? column([main.first, side.first, main.last, ...side.skip(1)])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: column(main)),
                const SizedBox(width: 40),
                Expanded(child: column(side)),
              ],
            ),
    );
  }

  Widget _today(StudyDashboard data) {
    final tasks = _tasks(data);
    final done = tasks.where((task) => task.done).length;
    final next = tasks.where((task) => !task.done).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: CardTitle('Le rang du jour', size: 22)),
            if (tasks.isNotEmpty)
              Text('$done sur ${tasks.length}',
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ],
        ),
        const SizedBox(height: 8),
        if (tasks.isEmpty)
          Text('Aucun contenu n\'est encore disponible pour votre concours.',
              style: TextStyle(color: AppTheme.muted)),
        for (final task in tasks) _TaskRow(task: task),
        if (next != null) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: next.open,
            child: Text('${done == 0 ? 'Commencer' : 'Continuer'} · '
                '${next.title}'),
          ),
        ] else if (tasks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Le rang du jour est tissé. Bravo !',
              style: TextStyle(
                  color: AppTheme.success, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => _openSection(2, 'quiz'),
            child: const Text('Faire un autre quiz'),
          ),
        ],
      ],
    );
  }

  Widget _weak(StudyDashboard data) {
    final weak = data.weak.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CardTitle('Vos points à renforcer', size: 20),
        const SizedBox(height: 10),
        if (weak.isEmpty)
          Text(
            data.startedThemes == 0
                ? 'Faites un premier quiz pour connaître votre niveau.'
                : 'Aucun thème sous ${kWeakRate.round()} % de bonnes '
                    'réponses. Continuez ainsi.',
            style: TextStyle(color: AppTheme.muted, height: 1.4),
          )
        else ...[
          for (final theme in weak)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child:
                  RateBar(label: theme.categoryName, rate: theme.successRate),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => _openSection(2, 'quiz'),
              child: const Text('Réviser ces thèmes'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _results(StudyDashboard data) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardTitle('Derniers résultats', size: 20),
          const SizedBox(height: 10),
          if (data.log.results.isEmpty)
            Text('Vos scores aux quiz apparaîtront ici.',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
          for (final result in data.log.results.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                      child: Text(result.title,
                          style: TextStyle(color: AppTheme.ink))),
                  const SizedBox(width: 12),
                  Text('${result.correct}/${result.total}',
                      style: TextStyle(
                          color: AppTheme.ink,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => ShellNav.instance.open(accountItem, section: 0),
              child: const Text('Voir ma progression'),
            ),
          ),
        ],
      );

  Widget _training(CandidateTraining training) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardTitle('Votre formation', size: 20),
          const SizedBox(height: 8),
          Text(training.formation.name, style: TextStyle(color: AppTheme.ink)),
          const SizedBox(height: 4),
          Text(training.enrollment.enrollmentStatus.label,
              style: TextStyle(color: AppTheme.muted, fontSize: 13)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => ShellNav.instance.selectSection(3),
              child: const Text('Ouvrir'),
            ),
          ),
        ],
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
        return IconButton(
          tooltip: 'Votre accès formateur est activé',
          icon: const Badge(
            backgroundColor: AppTheme.focus,
            smallSize: 8,
            child: Icon(Icons.notifications_active_outlined),
          ),
          onPressed: () => state.enterFormateur(
            name: application!.name,
            code: application.code!,
          ),
        );
      },
    );
  }
}

class _Task {
  const _Task({
    required this.motif,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.open,
  });

  final Motif motif;
  final String title;
  final String subtitle;
  final bool done;
  final VoidCallback open;
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task});

  final _Task task;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const Divider(),
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              minVerticalPadding: 12,
              leading: WeaveSwatch(motif: task.motif, done: task.done),
              title: Text(task.title,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w600)),
              subtitle: Text(task.subtitle,
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
              trailing: task.done
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check, size: 18, color: AppTheme.success),
                        const SizedBox(width: 6),
                        Text('Tissé',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.success)),
                      ],
                    )
                  : Icon(Icons.chevron_right, color: AppTheme.muted),
              onTap: task.open,
            ),
          ),
        ],
      );
}

/// Le pagne du candidat, le temps qu'il reste et les étapes faites.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.name,
    required this.contest,
    required this.examDate,
    required this.paths,
    required this.onEdit,
  });

  final String name;
  final String contest;
  final DateTime? examDate;
  final List<ThemePath> paths;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final date = examDate;
    final days = date == null ? null : daysBetween(DateTime.now(), date);
    final counting = days != null && days > 0;
    final total = paths.fold(0, (sum, path) => sum + path.steps.length);
    final done = paths.fold(0, (sum, path) => sum + path.done);
    final state = total > 0 && done == total
        ? 'est complet'
        : done > 0
            ? 'avance'
            : 'commence';

    final text = Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Votre pagne $state${name.isEmpty ? '' : ', $name'}',
                style: AppTheme.display(32, color: AppTheme.onFill)),
          ),
          const SizedBox(height: 10),
          Text(
              'Chaque étape terminée tisse un peu plus de motif, jusqu\'au '
              'concours.\n$contest',
              style: const TextStyle(
                  color: AppTheme.frameText, fontSize: 15, height: 1.45)),
          const SizedBox(height: 18),
          Wrap(
            spacing: 30,
            runSpacing: 14,
            children: [
              if (counting)
                _figure(
                    '$days', 'jour${days > 1 ? 's' : ''} avant le concours'),
              if (total > 0)
                _figure('$done / $total',
                    'étape${total > 1 ? 's' : ''} tissée${total > 1 ? 's' : ''}'),
            ],
          ),
          if (days != null && !counting)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                  days == 0
                      ? 'Votre concours est aujourd\'hui. Bon courage !'
                      : 'La date de votre concours est passée.',
                  style: const TextStyle(
                      color: AppTheme.onFill, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          TextButton.icon(
            style: TextButton.styleFrom(
                foregroundColor: AppTheme.frameAccent,
                disabledForegroundColor: AppTheme.frameAccent,
                padding: EdgeInsets.zero),
            onPressed: onEdit,
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(date == null
                ? 'Ajouter la date du concours'
                : counting || days == 0
                    ? longDate(date)
                    : 'Changer la date'),
          ),
        ],
      ),
    );

    final bands = [
      if (paths.isEmpty)
        for (final motif in Motif.all) (motif: motif, value: 0.0)
      else
        for (final path in paths)
          (motif: Motif.of(path.theme.id), value: path.ratio),
    ];
    return ColoredBox(
      color: AppTheme.frame,
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 760
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [WeaveLoom(bands: bands, height: 200), text],
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 330),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 6, child: WeaveLoom(bands: bands)),
                      const SizedBox(width: 24),
                      Expanded(flex: 5, child: text),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _figure(String value, String label) => MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: AppTheme.display(38, color: AppTheme.frameAccent)
                    .copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()])),
            Text(label,
                style:
                    const TextStyle(color: AppTheme.frameText, fontSize: 14)),
          ],
        ),
      );
}

/// La semaine : chaque journée de révision ajoute une bande au tissu.
class _WeekCloth extends StatelessWidget {
  const _WeekCloth({required this.log});

  final StudyLog log;

  static const _letters = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  static const _motifs = [1, 2, 5, 3, 4, 2, 1];

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final streak = log.streak(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CardTitle(
            streak == 0
                ? 'Tissez votre semaine'
                : streak == 1
                    ? '1 jour, le fil est lancé'
                    : '$streak jours sans rompre le fil',
            size: 22),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Row(
            children: [
              for (var i = 1; i <= 7; i++)
                Expanded(
                    child: _day(DateTime(today.year, today.month,
                        today.day - today.weekday + i))),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          log.studiedOn(today)
              ? 'La bande du jour est tissée. À demain !'
              : 'Un quiz ou une lecture du programme suffit pour tisser la '
                  'bande du jour.',
          style: TextStyle(fontSize: 14, color: AppTheme.muted, height: 1.4),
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
          WeaveDay(motif: done ? Motif.of(_motifs[day.weekday - 1]) : null),
          const SizedBox(height: 7),
          Text(_letters[day.weekday - 1],
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.muted)),
        ],
      ),
    );
  }
}
