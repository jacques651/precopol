import 'package:flutter/material.dart';

import '../screens/account_screen.dart';
import '../theme/app_theme.dart';

/// Explique pourquoi un compte est utile ici et propose de l'ouvrir.
class AccountNeeded extends StatelessWidget {
  const AccountNeeded({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: TextStyle(color: AppTheme.muted, height: 1.45)),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const AccountScreen(create: true))),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Créer un compte ou se connecter'),
          ),
        ],
      );
}
