import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/study_repository.dart';
import '../data/repositories/theme_path_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../models/theme_path.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import '../widgets/weave.dart';
import 'flashcards_screen.dart';
import 'knowledge_entry_detail_screen.dart';
import 'quiz_screen.dart';

/// Un thème et ses étapes, dans l'ordre conseillé.
class ThemeScreen extends StatefulWidget {
  const ThemeScreen({super.key, required this.themeId});

  final int themeId;

  @override
  State<ThemeScreen> createState() => _ThemeScreenState();
}

class _ThemeScreenState extends State<ThemeScreen>
    with ReloadOnNav<ThemeScreen, ({Subject subject, ThemePath path})> {
  @override
  Future<({Subject subject, ThemePath path})> fetch(AppState state) async {
    final groups = await ThemePathRepository().load(
      userId: state.user!.id,
      cycle: state.cycle ?? Cycle.officier,
      concoursType: state.concoursType,
    );
    return [
      for (final group in groups)
        for (final path in group.themes)
          if (path.theme.id == widget.themeId)
            (subject: group.subject, path: path),
    ].first;
  }

  Future<void> _open(ThemeStep step) async {
    final theme = data!.path.theme;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (page) => switch (step.kind) {
          StepKind.course => KnowledgeEntryDetailScreen(
              entry: step.course!,
              onRead: () => _markRead(page, StudyLog.course(step.course!.id!)),
            ),
          StepKind.flashcard => FlashcardsScreen(
              only: step.flashcard!.id,
              onRead: () =>
                  _markRead(page, StudyLog.flashcard(step.flashcard!.id)),
            ),
          StepKind.quiz => QuizScreen(category: theme),
          StepKind.test => QuizScreen.test(category: theme),
        },
      ),
    );
    if (mounted) await reload();
  }

  Future<void> _markRead(BuildContext page, String activity) async {
    final navigator = Navigator.of(page);
    try {
      await StudyRepository()
          .record(context.read<AppState>().user!.id, activity);
    } catch (error, stackTrace) {
      logRecoverableError('theme_screen', error, stackTrace);
    }
    if (page.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final content = data;
    return Scaffold(
      appBar: AppBar(title: Text(content?.path.theme.name ?? 'Thème')),
      body: PageBody.narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
          children: [
            if (content != null)
              ..._content(content.subject, content.path)
            else if (failed)
              LoadError(onRetry: reload)
            else
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(Subject subject, ThemePath path) => [
        Text('${subject.title} · coefficient ${subject.coefficient}',
            style: TextStyle(color: AppTheme.muted)),
        const SizedBox(height: 16),
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: CardTitle('Votre avancement')),
                  Text('${path.done} sur ${path.steps.length}',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: WeaveBand(
                    motif: Motif.of(path.theme.id), value: path.ratio),
              ),
              const SizedBox(height: 12),
              if (path.steps.isEmpty)
                Text('Ce thème n\'a pas encore de contenu.',
                    style: TextStyle(color: AppTheme.muted)),
              for (final (i, step) in path.steps.indexed)
                _step(i + 1, step, step == path.next),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (path.moreCourses > 0)
          TextButton(
            onPressed: () => ShellNav.instance
                .open(candidateSections[1].items.first, section: 1),
            child: Text('Voir les autres documents (${path.moreCourses})'),
          ),
        if (path.questions < kTestMinQuestions)
          Text(
              'Le test du thème s\'ouvrira quand il comptera au moins '
              '$kTestMinQuestions questions.',
              style: TextStyle(fontSize: 13, color: AppTheme.muted)),
      ];

  Widget _step(int number, ThemeStep step, bool isNext) => Column(
        children: [
          const Divider(),
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: step.done
                  ? WeaveSwatch(motif: Motif.of(data!.path.theme.id), size: 36)
                  : Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color:
                                isNext ? AppTheme.accent : AppTheme.fieldBorder,
                            width: isNext ? 2.5 : 1.5),
                      ),
                      child: Text('$number',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color:
                                  isNext ? AppTheme.accent : AppTheme.muted)),
                    ),
              title: Text(step.title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: Text(step.detail,
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
              trailing: Text(
                  step.done
                      ? 'Revoir'
                      : isNext
                          ? 'Continuer'
                          : 'Ouvrir',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.accent)),
              onTap: () => _open(step),
            ),
          ),
        ],
      );
}
