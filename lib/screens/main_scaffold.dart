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
        pages: [
          const AccueilTab(),
          const SectionHubScreen(
            section: 1,
            tagline: 'Les textes, les cours et les fiches de votre concours',
          ),
          const SectionHubScreen(
            section: 2,
            tagline: 'Choisissez selon le temps dont vous disposez',
          ),
          const TrainingHubScreen(),
          Builder(builder: candidateSections[4].items.first.build),
        ],
      );
}

/// Affiche la rubrique choisie. Les onglets du bas ne servent que si le menu
/// latéral n'est pas affiché.
class SectionScaffold extends StatefulWidget {
  const SectionScaffold({
    super.key,
    required this.sections,
    required this.pages,
  }) : assert(sections.length == pages.length);

  final List<NavSection> sections;
  final List<Widget> pages;

  @override
  State<SectionScaffold> createState() => _SectionScaffoldState();
}

class _SectionScaffoldState extends State<SectionScaffold> {
  /// Une rubrique n'est chargée qu'à sa première ouverture.
  final _visited = <int>{};

  @override
  Widget build(BuildContext context) {
    final nav = ShellNav.instance;
    final sidebar = ShellScope.hasSidebarOf(context);
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final pages = widget.pages;
        final index = nav.tab < pages.length ? nav.tab : 0;
        _visited.add(index);
        return Scaffold(
          body: IndexedStack(
            index: index,
            children: [
              for (var i = 0; i < pages.length; i++)
                _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
            ],
          ),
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
                        for (final section in widget.sections)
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
