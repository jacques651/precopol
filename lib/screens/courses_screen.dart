import 'package:flutter/material.dart';

import '../data/repositories/theme_path_repository.dart';
import '../models/enums.dart';
import '../models/theme_path.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import '../widgets/weave.dart';
import 'theme_screen.dart';

/// Cours du candidat : les thèmes de son concours, par matière.
class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen>
    with ReloadOnNav<CoursesScreen, List<SubjectPaths>> {
  @override
  Future<List<SubjectPaths>> fetch(AppState state) =>
      ThemePathRepository().load(
        userId: state.user!.id,
        cycle: state.cycle ?? Cycle.officier,
        concoursType: state.concoursType,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Cours')),
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            _banner(),
            PageBody(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data != null) ...[
                      if (data!.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 24),
                          child: StudyCard(
                              child: Text('Aucun thème n\'est encore '
                                  'disponible pour votre concours.')),
                        ),
                      for (final group in data!) ..._subject(group),
                    ] else if (failed)
                      LoadError(onRetry: reload),
                    const CardTitle('Toute la documentation', size: 20),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final item in candidateSections[1].items)
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 48)),
                            onPressed: () =>
                                ShellNav.instance.open(item, section: 1),
                            icon: Icon(item.icon, size: 20),
                            label: Text(item.label),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _banner() {
    final themes = [for (final group in data ?? const []) ...group.themes];
    final n = themes.length;
    return ColoredBox(
      color: AppTheme.frame,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageBody(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      n == 0
                          ? 'Vos bandes à tisser'
                          : '$n bande${n > 1 ? 's' : ''} à tisser',
                      style: AppTheme.display(30, color: AppTheme.onFill)),
                  const SizedBox(height: 8),
                  const Text(
                      'Chaque thème a son motif. Il apparaît à mesure que '
                      'vous avancez dans ses cours, ses fiches et ses '
                      'questions.',
                      style: TextStyle(
                          color: AppTheme.frameText,
                          fontSize: 15,
                          height: 1.45)),
                ],
              ),
            ),
          ),
          const WeaveEdge(),
        ],
      ),
    );
  }

  List<Widget> _subject(SubjectPaths group) => [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CardTitle(group.subject.title, size: 20),
            Text('Coefficient ${group.subject.coefficient}',
                style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ],
        ),
        const SizedBox(height: 12),
        for (final path in group.themes) ...[
          _ThemeCard(path: path),
          const SizedBox(height: 14),
        ],
        const SizedBox(height: 16),
      ];
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.path});

  final ThemePath path;

  String get _status {
    if (path.steps.isEmpty) return 'Contenu à venir';
    final next = path.next;
    if (next == null) return 'Terminé';
    return path.done == 0 ? 'À commencer' : 'Suite : ${next.title}';
  }

  @override
  Widget build(BuildContext context) =>
      MergeSemantics(child: Semantics(button: true, child: _card()));

  Widget _card() => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => ShellNav.instance.open(
            NavItem(
              id: 'theme-${path.theme.id}',
              icon: Icons.menu_book_outlined,
              label: path.theme.name,
              subtitle: '',
              builder: (_) => ThemeScreen(themeId: path.theme.id),
            ),
            section: 1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WeaveBand(motif: Motif.of(path.theme.id), value: path.ratio),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(path.theme.name, style: AppTheme.display(18)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                            child: Text(_status,
                                style: TextStyle(
                                    fontSize: 13, color: AppTheme.muted))),
                        if (path.steps.isNotEmpty)
                          Text('${path.done} sur ${path.steps.length}',
                              style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
