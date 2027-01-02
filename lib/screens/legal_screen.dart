import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Conditions d'utilisation et confidentialité. À relire à chaque nouvelle
/// donnée gardée par le serveur.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  /// Adresse publique où écrire, donnée à la compilation.
  static const contact = String.fromEnvironment('CONTACT_PUBLIC');

  static const sections = [
    (
      'Qui sommes-nous',
      'PRECO-POL est une plateforme privée d\'aide à la préparation des '
          'concours de la Police Nationale. Ce n\'est pas un site officiel : '
          'seuls les textes et avis publiés par l\'administration font foi. '
          'PRECO-POL ne garantit pas la réussite à un concours.'
    ),
    (
      'Votre compte',
      'Votre compte est personnel. Gardez votre mot de passe pour vous et '
          'donnez des renseignements exacts. Un mineur demande l\'accord d\'un '
          'parent avant de créer un compte.'
    ),
    (
      'Ce que nous gardons',
      'Votre nom, votre adresse e-mail, le concours préparé, vos résultats et '
          'votre programme de révision ; vos inscriptions et les paiements notés '
          'par votre formateur ; vos messages, questions et fichiers envoyés ; vos '
          'demandes Premium et la référence de leur paiement. Un formateur ajoute '
          'les renseignements de sa fiche. Votre mot de passe n\'est lisible par '
          'personne.'
    ),
    (
      'Qui peut lire vos données',
      'Vos résultats ne sont montrés à personne d\'autre. Votre formateur voit '
          'votre nom, votre concours, votre inscription et vos paiements pour '
          'ses formations. '
          'L\'administrateur voit votre nom, vos demandes et vos questions. Les '
          'messages du forum sont lus par tous les membres, avec votre nom. '
          'L\'administrateur peut accéder au serveur pour le faire fonctionner. '
          'Nous ne vendons pas vos données et n\'affichons pas de publicité '
          'qui vous suit.'
    ),
    (
      'Où elles se trouvent',
      'Le serveur est hébergé par Supabase, en dehors du Burkina Faso. Une copie '
          'de votre parcours reste aussi sur votre appareil pour fonctionner sans '
          'Internet : déconnectez-vous sur un appareil partagé.'
    ),
    (
      'Corriger ou supprimer',
      'Vous corrigez votre nom et votre concours dans « Mon profil ». Vous y '
          'supprimez aussi votre compte : vos données quittent alors le serveur '
          'aussitôt, sans retour possible. Un fichier que vous avez proposé et '
          'qui a été publié reste dans la médiathèque, sans votre nom. Une copie '
          'de sécurité peut garder vos données quelque temps.'
    ),
    (
      'Premium et formations',
      'Le prix et la durée du Premium sont affichés avant la demande. Il '
          's\'ouvre quand l\'administrateur a vérifié votre paiement. Une formation '
          'se paie directement au formateur, selon ses conditions : PRECO-POL ne '
          'reçoit pas cet argent et n\'intervient pas entre vous. Ne donnez à '
          'personne votre code secret Mobile Money.'
    ),
    (
      'Règles de conduite',
      'N\'envoyez que des documents que vous avez le droit de partager. Sont '
          'interdits : les sujets d\'un concours en cours, les documents '
          'confidentiels, les données d\'autres personnes, les insultes et les '
          'escroqueries. L\'administrateur peut retirer un contenu ou un accès.'
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Conditions et confidentialité')),
        body: PageBody.narrow(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final (title, text) in sections) _section(title, text),
              if (contact.isNotEmpty)
                _section(
                    'Nous écrire',
                    'Une question ou une demande sur vos '
                        'données : $contact.'),
            ],
          ),
        ),
      );

  Widget _section(String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink)),
            ),
            const SizedBox(height: 6),
            SelectableText(text,
                style: TextStyle(color: AppTheme.muted, height: 1.5)),
          ],
        ),
      );
}
