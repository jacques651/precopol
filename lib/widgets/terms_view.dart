import 'package:flutter/material.dart';

import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import 'study_widgets.dart';
import 'tariff_dialog.dart';

/// Conditions d'un formateur et moyens de le payer, à lire avant la demande.
class TermsView extends StatelessWidget {
  const TermsView({super.key, required this.terms, this.showPrices = true});

  final TrainerTerms terms;

  /// Faux sur une formation, qui a son propre prix.
  final bool showPrices;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: AppTheme.muted, height: 1.4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showPrices && terms.prices.isNotEmpty) ...[
          StudyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CardTitle('Ses tarifs'),
                const SizedBox(height: 4),
                for (final price in terms.prices) TariffRow(tariff: price),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Ses conditions'),
              const SizedBox(height: 6),
              Text(
                  terms.conditions.trim().isEmpty
                      ? 'Le formateur n\'a pas écrit de conditions. Demandez-les '
                          'dans votre message.'
                      : terms.conditions.trim(),
                  style: terms.conditions.trim().isEmpty
                      ? muted
                      : TextStyle(color: AppTheme.ink, height: 1.45)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        StudyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CardTitle('Ses moyens de paiement'),
              const SizedBox(height: 6),
              if (terms.methods.isEmpty)
                Text('Il ne les a pas encore indiqués.', style: muted),
              for (final method in terms.methods)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      const IconTile(Icons.payments_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(method.name,
                                style: TextStyle(
                                    color: AppTheme.ink,
                                    fontWeight: FontWeight.w600)),
                            if (method.number.isNotEmpty ||
                                method.holder.isNotEmpty)
                              SelectableText(
                                  [method.number, method.holder]
                                      .where((text) => text.isNotEmpty)
                                      .join(' · '),
                                  style: TextStyle(color: AppTheme.ink)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (terms.methods.isNotEmpty && !terms.numbersShown)
                Text('Les numéros s\'affichent quand il vous a accepté.',
                    style: muted),
              const SizedBox(height: 8),
              Text(
                  'Vous payez directement le formateur. PRECO-POL ne reçoit '
                  'rien et ne prend pas de commission. Attendez son accord '
                  'avant de payer.',
                  style: muted),
            ],
          ),
        ),
      ],
    );
  }
}
