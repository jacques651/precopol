import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

/// Bouton de barre d'application : bascule entre clair et sombre.
class ThemeModeButton extends StatelessWidget {
  const ThemeModeButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: AppTheme.isDark ? 'Mode clair' : 'Mode sombre',
        icon: Icon(AppTheme.isDark
            ? Icons.light_mode_outlined
            : Icons.dark_mode_outlined),
        onPressed: ThemeController.instance.toggle,
      );
}
