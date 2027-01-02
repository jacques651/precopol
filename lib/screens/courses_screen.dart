import 'package:flutter/material.dart';

import '../data/repositories/theme_path_repository.dart';
import '../models/enums.dart';
import '../models/theme_path.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/horizon.dart';
import '../widgets/page_body.dart';
import '../widgets/reload_on_nav.dart';
import '../widgets/study_widgets.dart';
import 'theme_screen.dart';
import '../models/library.dart';
import '../widgets/trainer_contents_card.dart';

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
        body: PageBody.narrow(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            children: [
              const TrainerContentsCard(LibrarySpace.courses,
                  margin: EdgeInsets.only(bottom: 20)),
              if (data != null) ...[
                if (data!.isEmpty)
                  const StudyCard(
                      child: Text('Aucun thème n\'est encore disponible pour '
                          'votre concours.')),
                for (final group in data!) ..._subject(group),
              ] else if (failed)
                LoadError(onRetry: reload),
              Text('Toute la documentation',
                  style: TextStyle(fontSize: 14, color: AppTheme.muted)),
              const SizedBox(height: 4),
              for (final item in candidateSections[1].items)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: EdgeInsets.zero,
                        textStyle: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600)),
                    onPressed: () => ShellNav.instance.open(item, section: 1),
                    child: Text(item.label),
                  ),
                ),
            ],
          ),
        ),
      );

  List<Widget> _subject(SubjectPaths group) => [
        Text(
            '${group.subject.title} · '
            'coefficient ${group.subject.coefficient}',
            style: TextStyle(fontSize: 14, color: AppTheme.muted)),
        const SizedBox(height: 4),
        for (final path in group.themes) _ThemeRow(path: path),
        const SizedBox(height: 32),
      ];
}

class _ThemeRow extends StatelessWidget {
  const _ThemeRow({required this.path});

  final ThemePath path;

  String get _status {
    if (path.steps.isEmpty) return 'Contenu à venir';
    final next = path.next;
    if (next == null) return 'Terminé';
    return path.done == 0 ? 'À commencer' : 'Suite : ${next.title}';
  }

  @override
  Widget build(BuildContext context) =>
      MergeSemantics(child: Semantics(button: true, child: _row()));

  Widget _row() => Material(
        type: MaterialType.transparency,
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
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.border))),
            child: Row(
              children: [
                SunDisc(value: path.ratio),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(path.theme.name,
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.ink)),
                      const SizedBox(height: 4),
                      Text(_status,
                          style:
                              TextStyle(fontSize: 14, color: AppTheme.muted)),
                    ],
                  ),
                ),
                if (path.steps.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Text('${path.done} sur ${path.steps.length}',
                      style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.muted,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ],
              ],
            ),
          ),
        ),
      );
}
