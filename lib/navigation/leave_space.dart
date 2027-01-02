import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Quitte l'espace Formateur ou Administrateur, après confirmation.
Future<void> confirmLeaveSpace(BuildContext context, AppState state) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Quitter l\'espace'),
      content: const Text(
        'Vous reviendrez à l\'espace public. Vos données restent '
        'enregistrées.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Annuler'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
          child: const Text('Quitter'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  // Laisse le dialogue se fermer avant de basculer l'écran racine.
  await Future<void>.delayed(const Duration(milliseconds: 350));
  if (context.mounted) {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
  await state.switchToCandidat();
  state.openEntrance();
}
