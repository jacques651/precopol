import 'package:flutter/material.dart';

import '../data/repositories/theme_path_repository.dart';
import '../models/enums.dart';
import '../models/theme_path.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tile_grid.dart';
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
        body: PageBody(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            children: [
              Text(
                  'Chaque thème réunit ses cours, ses fiches et ses questions.',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 20),
              if (data != null) ...[
                if (data!.isEmpty)
                  const StudyCard(
                      child: Text('Aucun thème n\'est encore disponible pour '
                          'votre concours.')),
                for (final group in data!) ..._subject(group),
              ] else if (failed)
                LoadError(onRetry: reload),
              const CardTitle('Toute la documentation'),
              const SizedBox(height: 12),
              TileGrid(
                children: [
                  for (final item in candidateSections[1].items)
                    PastelTile(
                      icon: item.icon,
                      title: item.label,
                      subtitle: item.subtitle,
                      onTap: () => ShellNav.instance.open(item, section: 1),
                    ),
                ],
              ),
            ],
          ),
        ),
      );

  List<Widget> _subject(SubjectPaths group) => [
        Wrap(
          spacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CardTitle(group.subject.title),
            Text('Coefficient ${group.subject.coefficient}',
                style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 600
                ? 1
                : constraints.maxWidth < 960
                    ? 2
                    : 3;
            final width = (constraints.maxWidth - 14 * (columns - 1)) / columns;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final path in group.themes)
                  SizedBox(width: width, child: _ThemeCard(path: path)),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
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
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(path.theme.name,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.ink)),
                const SizedBox(height: 12),
                StudyBar(value: path.ratio),
                const SizedBox(height: 10),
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
        ),
      );
}
