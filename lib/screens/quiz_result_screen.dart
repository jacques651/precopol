import 'package:flutter/material.dart';

import '../models/study.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'quiz_screen.dart';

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
    this.themeValidated,
    this.again,
  });

  /// Recommence la même série, quand elle n'entre pas dans les révisions.
  final WidgetBuilder? again;

  /// Seulement pour le test d'un thème.
  final bool? themeValidated;

  double get rate => total == 0 ? 0 : correct / total * 100;

  @override
  Widget build(BuildContext context) {
    final passed = themeValidated ?? rate >= 50;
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
            Text(
                '$correct bonne${correct > 1 ? 's' : ''} '
                'réponse${correct > 1 ? 's' : ''} sur $total',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: AppTheme.muted)),
            const SizedBox(height: 8),
            Text(categoryName,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted)),
            if (themeValidated != null) ...[
              const SizedBox(height: 16),
              Text(
                  themeValidated!
                      ? 'Thème validé. Bravo !'
                      : 'Il faut ${kTestPassRate.round()} % de bonnes réponses '
                          'pour valider le thème.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppTheme.ink, fontWeight: FontWeight.w600)),
            ],
            const Spacer(),
            if (again != null || correct < total) ...[
              OutlinedButton(
                onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                        builder: again ?? (_) => const QuizScreen.mistakes())),
                child:
                    Text(again == null ? 'Revoir mes erreurs' : 'Recommencer'),
              ),
              const SizedBox(height: 10),
            ],
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Terminer'),
            ),
          ],
        ),
      )),
    );
  }
}
