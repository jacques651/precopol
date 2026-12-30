import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Remplace une fonction qui n'est pas encore ouverte.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: PageBody.narrow(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.schedule, size: 48, color: AppTheme.accent),
                  const SizedBox(height: 16),
                  Text(
                    'Bientôt disponible',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cette fonction n\'est pas encore ouverte dans la version '
                    'de test. Les cours, les annales, les quiz et les examens '
                    'blancs sont accessibles.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
