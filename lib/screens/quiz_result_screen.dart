import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Écran de fin de série QCM.
class QuizResultScreen extends StatelessWidget {
  final int total;
  final int correct;
  final String categoryName;

  const QuizResultScreen({
    super.key,
    required this.total,
    required this.correct,
    required this.categoryName,
  });

  double get rate => total == 0 ? 0 : correct / total * 100;

  @override
  Widget build(BuildContext context) {
    final passed = rate >= 50;
    final color = passed ? AppTheme.success : AppTheme.danger;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Résultat')),
      body: PageBody.narrow(
          child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            Icon(passed ? Icons.emoji_events : Icons.trending_up,
                size: 72, color: color),
            const SizedBox(height: 16),
            Text('${rate.toStringAsFixed(0)} %',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 44, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text('$correct bonnes réponses sur $total',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: AppTheme.muted)),
            const SizedBox(height: 8),
            Text(categoryName,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted)),
            const Spacer(),
            FilledButton(
              onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
              child: const Text('Retour à l’accueil'),
            ),
          ],
        ),
      )),
    );
  }
}
