import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';

/// Mention à garder près de [SunrisePicture].
const pictureNotice =
    'Image d\'illustration créée par intelligence artificielle';

/// Le disque de « L'aube », avec un candidat au travail. Personne fictive.
/// Pour changer l'image, remplacer le fichier (format 3:2).
class SunrisePicture extends StatelessWidget {
  const SunrisePicture({super.key, required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: .86,
          child: Container(
            width: 2 * radius,
            height: 2 * radius,
            padding: EdgeInsets.all(radius * .035),
            decoration: const BoxDecoration(
                color: AppTheme.frameAccent, shape: BoxShape.circle),
            child: ClipOval(
              child: Image.asset(
                'assets/images/illustration_accueil.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(-.42, 0),
                semanticLabel: 'Un policier en tenue prépare son concours à '
                    'son bureau, avec un livre et un cahier',
              ),
            ),
          ),
        ),
      );
}

/// Les trois raisons de commencer, en quelques mots.
class Promises extends StatelessWidget {
  const Promises({super.key});

  static const _items = [
    (
      Icons.menu_book_outlined,
      'Apprenez',
      'Des cours et des fiches, matière par matière.'
    ),
    (
      Icons.check_circle_outline,
      'Entraînez-vous',
      'Des quiz où chaque réponse est expliquée.'
    ),
    (
      Icons.timer_outlined,
      'Mesurez-vous',
      'Des examens blancs chronométrés, comme le jour du concours.'
    ),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final items = [
            for (final (icon, title, text) in _items)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 26, color: AppTheme.accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: TextStyle(
                                color: AppTheme.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(text,
                            style: TextStyle(
                                color: AppTheme.muted,
                                fontSize: 15,
                                height: 1.45)),
                      ],
                    ),
                  ),
                ],
              ),
          ];
          return constraints.maxWidth < 700
              ? Column(spacing: 22, children: items)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 40,
                  children: [for (final item in items) Expanded(child: item)],
                );
        },
      );
}

/// Tout ce qu'il faut savoir pour décider, replié.
class CommonQuestions extends StatelessWidget {
  const CommonQuestions({super.key});

  static String _exams(ConcoursType type) => [
        for (final cycle in type.corps) cycle.label.replaceAll(' de Police', '')
      ].join(', ').toLowerCase();

  static Map<String, String> get _answers => {
        'Quels concours puis-je préparer ?':
            'Concours direct, pour entrer dans la Police : '
                '${_exams(ConcoursType.direct)}.\n'
                'Concours professionnel, pour les policiers en activité : '
                '${_exams(ConcoursType.professionnel)}.',
        'Je suis candidat, comment commencer ?':
            'Indiquez votre nom et le concours préparé. Apprenez, '
                'entraînez-vous, puis suivez vos progrès.',
        'Je suis formateur, comment participer ?':
            'Présentez-vous et déposez votre demande. Une fois validée par '
                'l\'administrateur, publiez vos formations et acceptez vos '
                'membres.',
        'Est-ce gratuit ?':
            'Créer son parcours est gratuit. Certains contenus sont marqués '
                '« Premium » et un formateur peut fixer le prix de sa '
                'formation : vous voyez le montant avant de payer.'
                '${kPublicTest ? ' Dans cette version de test, tous les '
                    'contenus sont ouverts et aucun paiement n\'est demandé.' : ''}',
        'Faut-il un formateur ?':
            'Non, vous pouvez réviser seul. Pour être accompagné, envoyez une '
                'demande à un formateur de la liste : s\'il l\'accepte, vous '
                'devenez l\'un de ses membres.',
        'Est-ce le site officiel du concours ?':
            'Non. PRECO-POL aide à se préparer. Les dates, les conditions et '
                'l\'inscription sont fixées par les communiqués officiels : '
                'lisez-les toujours avant de déposer votre dossier.',
      };

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final MapEntry(key: question, value: answer) in _answers.entries)
            DecoratedBox(
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.border))),
              child: Material(
                type: MaterialType.transparency,
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 18),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(question,
                      style: TextStyle(
                          color: AppTheme.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w500)),
                  children: [
                    Text(answer,
                        style: TextStyle(color: AppTheme.muted, height: 1.5)),
                  ],
                ),
              ),
            ),
        ],
      );
}
