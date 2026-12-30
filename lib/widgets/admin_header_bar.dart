import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_shell.dart';
import 'theme_mode_button.dart';

/// Barre d'application de l'administration et de ses demandes en attente.
class AdminHeaderBar extends StatelessWidget implements PreferredSizeWidget {
  const AdminHeaderBar({
    super.key,
    required this.pendingRequests,
    required this.onOpenRequests,
    required this.onRefresh,
    required this.onLogout,
  });

  final int pendingRequests;
  final VoidCallback onOpenRequests;
  final VoidCallback onRefresh;
  final VoidCallback onLogout;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) => AppBar(
        elevation: 0,
        backgroundColor: AppTheme.frame,
        foregroundColor: AppTheme.onFill,
        toolbarHeight: 64,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.onFill.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.admin_panel_settings, size: 22),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Espace Admin',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Text('Gestion de la plateforme',
                    style: TextStyle(
                        color: AppTheme.onFill.withValues(alpha: 0.72),
                        fontSize: 11)),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Demandes en attente',
            onPressed: onOpenRequests,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_none_outlined),
                if (pendingRequests > 0)
                  Positioned(
                    right: -7,
                    top: -7,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                          color: AppTheme.dangerFill, shape: BoxShape.circle),
                      child: Text(
                          pendingRequests > 9 ? '9+' : '$pendingRequests',
                          style: const TextStyle(
                              color: AppTheme.onFill,
                              fontSize: 9,
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh_outlined),
          ),
          if (!ShellScope.hasSidebarOf(context)) const ThemeModeButton(),
          IconButton(
            tooltip: 'Quitter',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      );
}
