import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Bannière de page. Elle garde les mêmes couleurs en clair et en sombre.
class HeaderBanner extends StatelessWidget {
  const HeaderBanner({
    super.key,
    this.icon,
    required this.title,
    required this.tagline,
    this.trailing,
  });

  /// Sans icône, la bannière affiche le logo.
  final IconData? icon;
  final String title;
  final String tagline;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(colors: AppTheme.heroGradient),
        ),
        child: Row(
          children: [
            if (icon == null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('assets/images/preco_pn_logo.jpeg',
                    height: 48, width: 48, fit: BoxFit.cover),
              )
            else
              Icon(icon, size: 34, color: AppTheme.frameIcon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: AppTheme.onFill,
                          fontSize: 20,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(tagline,
                      style: const TextStyle(
                          color: AppTheme.frameAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      );
}
