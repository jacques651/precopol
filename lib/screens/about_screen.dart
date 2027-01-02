import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/horizon.dart';
import '../widgets/page_body.dart';

/// « PRECO-POL, c'est quoi ? » : présentation ouverte depuis l'accueil public.
class AboutScreen extends StatelessWidget {
  const AboutScreen(
      {super.key, required this.onCandidate, required this.onTrainer});

  final VoidCallback onCandidate;
  final VoidCallback onTrainer;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: AppTheme.sky,
            ),
          ),
          child: LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            return Stack(
              children: [
                if (wide)
                  const Positioned(
                      left: -70, bottom: 0, child: Sunrise(radius: 190)),
                Positioned.fill(
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      child: PageBody(
                        maxWidth: 1240,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                              20, wide ? 20 : 8, 20, wide ? 14 : 28),
                          child: wide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                        width: 410,
                                        child: _intro(context, wide)),
                                    const SizedBox(width: 48),
                                    Expanded(child: _details()),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _intro(context, wide),
                                    const SizedBox(height: 28),
                                    _details(),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }),
        ),
      );

  /// Ferme la page avant d'ouvrir l'espace choisi.
  void _leave(BuildContext context, VoidCallback open) {
    Navigator.pop(context);
    open();
  }

  Widget _intro(BuildContext context, bool wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: 'Revenir à l\'accueil',
            color: AppTheme.frameAccent,
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back),
          ),
          SizedBox(height: wide ? 12 : 4),
          Semantics(
            header: true,
            child: Text('PRECO\u2011POL,\nc\'est quoi ?',
                style: TextStyle(
                    color: AppTheme.onFill,
                    fontSize: wide ? 40 : 32,
                    height: 1.14,
                    letterSpacing: -1,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 16),
          const Text(
            'PRECO-POL est une plateforme de préparation aux concours de la '
            'Police nationale du Burkina Faso. Vous êtes étudiant et vous '
            'voulez entrer dans la Police ? Vous êtes déjà policier et vous '
            'voulez monter en grade ? Vous êtes au bon endroit.',
            style:
                TextStyle(color: AppTheme.frameText, fontSize: 16, height: 1.5),
          ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundBuilder: AppTheme.plainBackground,
                  backgroundColor: AppTheme.frameAccent,
                  foregroundColor: AppTheme.frame,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                ),
                onPressed: () => _leave(context, onCandidate),
                child: const Text('Je suis candidat'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  // Le bouton peut passer devant le disque clair.
                  backgroundColor: AppTheme.frame,
                  foregroundColor: AppTheme.frameAccent,
                  side: const BorderSide(color: AppTheme.frameAccent),
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                ),
                onPressed: () => _leave(context, onTrainer),
                child: const Text('Je suis formateur'),
              ),
            ],
          ),
        ],
      );

  Widget _details() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _part(
                      'Un accueil ouvert à tous',
                      'L\'espace public présente la plateforme, sans '
                          'inscription. Vous choisissez ensuite votre profil : '
                          'candidat ou formateur.'),
                  const Divider(height: 22),
                  _profile('Vous êtes candidat'),
                  _text('Vous avancez à votre rythme, selon vos moyens.'),
                  const SizedBox(height: 10),
                  _part(
                      'L\'espace gratuit',
                      'Il vous donne l\'essentiel pour commencer : des cours et '
                          'des exercices en nombre limité, pour découvrir la '
                          'plateforme et prendre de bonnes habitudes.'),
                  const SizedBox(height: 10),
                  _part(
                      'L\'espace Premium',
                      'Il vous permet d\'aller plus loin par vous-même. Vous '
                          'accédez à davantage de cours, de sujets et de '
                          'documents publiés par l\'administrateur, et vous '
                          'pouvez lui poser vos questions.'),
                  const SizedBox(height: 10),
                  _part(
                      'Un formateur',
                      'Il peut aussi vous accompagner. Consultez la liste, '
                          'lisez les présentations et envoyez votre demande. '
                          'Une fois les conditions remplies, vous rejoignez sa '
                          'formation.'),
                  const Divider(height: 22),
                  _profile('Vous êtes formateur'),
                  _text(
                      'Remplissez votre fiche. Dès que l\'administrateur l\'a '
                      'validée, votre espace est créé, et vous le gérez '
                      'librement : vos documents, vos sessions, vos candidats '
                      'et vos moyens de paiement. L\'administration '
                      'n\'intervient pas dans vos formations.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: 'PRECO-POL : votre concours se prépare ici. ',
                  style: TextStyle(
                      color: AppTheme.onFill, fontWeight: FontWeight.w600)),
              TextSpan(text: 'Ce n\'est pas le site officiel des concours.'),
            ]),
            textAlign: TextAlign.end,
            style: TextStyle(color: AppTheme.frameText, fontSize: 13.5),
          ),
        ],
      );

  Widget _profile(String text) => Semantics(
        header: true,
        child: Text(text,
            style: TextStyle(
                color: AppTheme.accent,
                fontSize: 17,
                fontWeight: FontWeight.w600)),
      );

  Widget _part(String title, String text) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  color: AppTheme.ink,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600)),
          _text(text),
        ],
      );

  Widget _text(String text) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(text,
            style:
                TextStyle(color: AppTheme.muted, fontSize: 14.5, height: 1.4)),
      );
}
