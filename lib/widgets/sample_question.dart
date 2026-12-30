import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Question d'essai de la page de démarrage. Rien n'est enregistré.
class SampleQuestion extends StatefulWidget {
  const SampleQuestion({super.key, required this.onStart});

  final VoidCallback onStart;

  @override
  State<SampleQuestion> createState() => _SampleQuestionState();
}

class _SampleQuestionState extends State<SampleQuestion> {
  static const _answers = [
    'Le maire',
    'Le procureur du Faso',
    'Le gouverneur',
  ];
  static const _correct = 1;

  int? _chosen;

  @override
  Widget build(BuildContext context) {
    final answered = _chosen != null;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ESSAYEZ TOUT DE SUITE',
              style: TextStyle(
                color: AppTheme.accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Qui dirige et contrôle l\'activité des officiers de police '
              'judiciaire ?',
              style: TextStyle(
                color: AppTheme.ink,
                fontSize: 17,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < _answers.length; i++) _answer(i, answered),
            if (answered) ...[
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  '${_chosen == _correct ? 'Bonne réponse !' : 'Pas tout à fait.'} '
                  'La police judiciaire est exercée sous la direction du '
                  'procureur du Faso.',
                  style: TextStyle(color: AppTheme.ink, height: 1.45),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: widget.onStart,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Continuer l\'entraînement'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _answer(int index, bool answered) {
    final right = answered && index == _correct;
    final wrong = answered && index == _chosen && index != _correct;
    final color = right
        ? AppTheme.success
        : wrong
            ? AppTheme.danger
            : AppTheme.fieldBorder;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          minimumSize: const Size.fromHeight(48),
          foregroundColor: AppTheme.ink,
          disabledForegroundColor: AppTheme.ink,
          backgroundColor: AppTheme.card,
          disabledBackgroundColor:
              right || wrong ? color.withValues(alpha: 0.10) : AppTheme.card,
          side: BorderSide(color: color, width: right || wrong ? 2 : 1),
        ),
        onPressed: answered ? null : () => setState(() => _chosen = index),
        child: Row(
          children: [
            Expanded(child: Text(_answers[index])),
            if (right) Icon(Icons.check_circle, color: color, size: 20),
            if (wrong) Icon(Icons.cancel, color: color, size: 20),
          ],
        ),
      ),
    );
  }
}
