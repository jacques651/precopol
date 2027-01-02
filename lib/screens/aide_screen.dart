import 'package:flutter/material.dart';

import '../config/features.dart';
import '../config/public_test.dart';
import '../data/account_service.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'legal_screen.dart';

/// Écran « Aide et guide » — présentation simple et lisible de l'application.
class AideScreen extends StatelessWidget {
  const AideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Aide et guide')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _Section(
            icon: Icons.flag_outlined,
            title: 'Objectif',
            text: 'PRECO-POL t\'accompagne dans la préparation aux '
                'concours de la Police Nationale du Burkina Faso. '
                'Tout fonctionne hors connexion, sur ton appareil.',
          ),
          const _Section(
            icon: Icons.quiz_outlined,
            title: 'S\'entraîner',
            text: 'Fais des séries de QCM par thème, avec correction sourcée '
                'sur les textes. Suis ta progression dans « Mon profil ».',
          ),
          const _Section(
            icon: Icons.assignment_outlined,
            title: 'Concours blanc',
            text:
                'Compose sur des épreuves complètes chronométrées. Le corrigé '
                'se débloque à la fin du temps imparti.',
          ),
          if (kAiReady)
            const _Section(
              icon: Icons.smart_toy_outlined,
              title: 'Assistant IA',
              text:
                  'Pose tes questions : l\'assistant répond à partir de la banque '
                  'locale, même sans Internet. En ligne, il reformule davantage.',
            ),
          if (kPublicTest)
            const _Section(
              icon: Icons.workspace_premium_outlined,
              title: 'Les trois espaces',
              text:
                  'Le bouton « Accueil public », tout en haut, ramène au choix '
                  'entre candidat et formateur. L\'espace administrateur est '
                  'réservé à l\'administrateur. Vos essais restent sur cet '
                  'appareil.',
            )
          else
            AccountService.instance != null
                ? const _Section(
                    icon: Icons.workspace_premium_outlined,
                    title: 'Formateur / Administrateur',
                    text:
                        'Créez un compte, puis déposez une demande depuis « Mon '
                        'profil ». L\'administrateur la valide et votre espace '
                        'formateur s\'ouvre.',
                  )
                : const _Section(
                    icon: Icons.workspace_premium_outlined,
                    title: 'Formateur / Administrateur',
                    text:
                        'Accès réservé, depuis la page de démarrage. Le formateur gère '
                        'ses formations, participants et paiements ; l\'administrateur '
                        'crée les codes d\'accès formateurs.',
                  ),
          TextButton.icon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute<void>(builder: (_) => const LegalScreen())),
            icon: const Icon(Icons.privacy_tip_outlined),
            label: const Text('Conditions et confidentialité'),
          ),
        ],
      )),
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Section({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
            child: Icon(icon, color: AppTheme.primary, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppTheme.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
