import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/offline_banner.dart';
import 'accueil_tab.dart';
import 'bibliotheque_tab.dart';
import 'community_hub_screen.dart';
import 'training_hub_screen.dart';

/// Shell principal PRECO-PN pour le candidat.
class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _index = 0;

  final List<Widget> _tabs = const <Widget>[
    AccueilTab(),
    BibliothequeTab(),
    TrainingHubScreen(),
    CommunityHubScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const OfflineBanner(),
          NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            indicatorColor: AppTheme.accent.withValues(alpha: 0.16),
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Parcours',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'Autoform.',
              ),
              NavigationDestination(
                icon: Icon(Icons.school_outlined),
                selectedIcon: Icon(Icons.school),
                label: 'Formation',
              ),
              NavigationDestination(
                icon: Icon(Icons.forum_outlined),
                selectedIcon: Icon(Icons.forum),
                label: 'Communauté',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
