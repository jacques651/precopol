import 'package:flutter/material.dart';

import 'theme_mode_button.dart';

/// Barre des pages de l'administration.
class AdminHeaderBar extends StatelessWidget implements PreferredSizeWidget {
  const AdminHeaderBar({
    super.key,
    required this.title,
    required this.onRefresh,
    required this.onLogout,
  });

  final String title;
  final VoidCallback onRefresh;
  final VoidCallback onLogout;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) => AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_outlined),
          ),
          const ThemeModeButton(),
          IconButton(
            tooltip: 'Quitter',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      );
}
