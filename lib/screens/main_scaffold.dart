import 'package:flutter/material.dart';

import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../widgets/app_shell.dart';
import '../widgets/offline_banner.dart';
import 'accueil_tab.dart';
import 'section_hub_screen.dart';
import 'training_hub_screen.dart';

/// Espace candidat.
class MainScaffold extends StatelessWidget {
  const MainScaffold({super.key});

  @override
  Widget build(BuildContext context) => SectionScaffold(
        sections: candidateSections,
        pages: const [
          AccueilTab(),
          SectionHubScreen(
            section: 1,
            tagline: 'Cours, fiches et annales de votre concours',
          ),
          SectionHubScreen(
            section: 2,
            tagline: 'Quiz, examens blancs et exercices sur mesure',
          ),
          TrainingHubScreen(),
          SectionHubScreen(
            section: 4,
            tagline: 'Entraide ouverte à tous et groupes privés de session',
          ),
        ],
      );
}

/// Affiche la rubrique choisie. Les onglets du bas ne servent que si le menu
/// latéral n'est pas affiché.
class SectionScaffold extends StatelessWidget {
  const SectionScaffold({
    super.key,
    required this.sections,
    required this.pages,
  }) : assert(sections.length == pages.length);

  final List<NavSection> sections;
  final List<Widget> pages;

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    final sidebar = ShellScope.hasSidebarOf(context);
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final index = nav.tab < pages.length ? nav.tab : 0;
        return Scaffold(
          body: IndexedStack(index: index, children: pages),
          bottomNavigationBar: sidebar
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const OfflineBanner(),
                    NavigationBar(
                      selectedIndex: index,
                      onDestinationSelected: nav.selectSection,
                      destinations: [
                        for (final section in sections)
                          NavigationDestination(
                            icon: Icon(section.icon),
                            label: section.label,
                          ),
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}
