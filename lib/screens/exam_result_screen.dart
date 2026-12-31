import 'package:flutter/material.dart';

import '../models/exam.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Résultat de l'examen blanc, avec application de la note éliminatoire.
class ExamResultScreen extends StatelessWidget {
  final ExamSession session;
  const ExamResultScreen({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final eliminated = session.isEliminated;
    final passed = !eliminated && session.globalScore >= 10;
    final color = passed ? AppTheme.success : AppTheme.danger;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Résultat de l\'examen blanc')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          Center(
            child: Text('${session.globalScore.toStringAsFixed(2)} / 20',
                style: TextStyle(
                    fontSize: 44, fontWeight: FontWeight.w800, color: color)),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color),
            ),
            child: Row(
              children: [
                Icon(passed ? Icons.verified_outlined : Icons.error_outline,
                    color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(session.mention,
                      style:
                          TextStyle(color: color, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Text('Détail par épreuve',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          ...session.results.map((r) => Card(
                child: ListTile(
                  title: Text(r.subjectTitle),
                  subtitle: Text('Coefficient ${r.coefficient}'),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${r.score.toStringAsFixed(2)}/20',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: r.isEliminatory
                                  ? AppTheme.danger
                                  : AppTheme.primary)),
                      if (r.isEliminatory)
                        Text('Éliminatoire',
                            style: TextStyle(
                                fontSize: 11, color: AppTheme.danger)),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 8),
          Text(
            'Règle appliquée : une note inférieure à 07/20 à l’une des épreuves '
            'entraîne l’élimination, quel que soit le score global.',
            style: TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Terminer'),
          ),
        ],
      )),
    );
  }
}
