import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/contact.dart';

/// Boutons pour joindre l'administrateur. Vide tant qu'aucun contact n'est
/// donné.
class ContactLinks extends StatelessWidget {
  const ContactLinks({super.key, this.links});

  /// Remplacés dans les tests.
  final List<ContactLink>? links;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          for (final link in links ?? contactLinks())
            TextButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                var opened = false;
                try {
                  opened = await launchUrl(link.url,
                      mode: LaunchMode.externalApplication);
                } catch (_) {
                  // Aucune application ne sait ouvrir ce lien.
                }
                if (!opened) {
                  messenger.showSnackBar(SnackBar(content: Text(link.label)));
                }
              },
              child: Text(link.label),
            ),
        ],
      );
}
