import 'package:flutter/material.dart';

import '../navigation/shell_nav.dart';
import 'accueil_tab.dart';
import 'courses_screen.dart';
import 'forum_screen.dart';
import 'practice_screen.dart';
import 'training_hub_screen.dart';

/// Espace candidat.
class MainScaffold extends StatelessWidget {
  const MainScaffold({super.key});

  @override
  Widget build(BuildContext context) => const SectionScaffold(
        pages: [
          AccueilTab(),
          CoursesScreen(),
          PracticeScreen(),
          TrainingHubScreen(),
          ForumScreen(),
        ],
      );
}

/// Affiche la page choisie dans le menu. Les autres restent en mémoire.
class SectionScaffold extends StatefulWidget {
  const SectionScaffold({super.key, required this.pages});

  /// Dans l'ordre des pages permanentes de l'espace.
  final List<Widget> pages;

  @override
  State<SectionScaffold> createState() => _SectionScaffoldState();
}

class _SectionScaffoldState extends State<SectionScaffold> {
  /// Une page n'est chargée qu'à sa première ouverture.
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final pages = widget.pages;
        final index = nav.tab < pages.length ? nav.tab : 0;
        _visited.add(index);
        return IndexedStack(
          index: index,
          children: [
            for (var i = 0; i < pages.length; i++)
              _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
          ],
        );
      },
    );
  }
}
