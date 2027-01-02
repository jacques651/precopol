import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';
import 'study_widgets.dart';

/// Personne fictive. Pour changer l'image, remplacer le fichier (format 3:2).
class WelcomePicture extends StatelessWidget {
  const WelcomePicture({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 3 / 2,
              child: Image.asset(
                'assets/images/illustration_accueil.jpg',
                fit: BoxFit.cover,
                semanticLabel: 'Un policier en tenue prépare son concours à '
                    'son bureau, avec un livre et un cahier',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('Image d\'illustration créée par intelligence artificielle',
              style: TextStyle(color: AppTheme.muted, fontSize: 12)),
        ],
      );
}

/// Concours préparés, tels que l'inscription les propose.
class ExamsCovered extends StatelessWidget {
  const ExamsCovered({super.key});

  static const _who = {
    ConcoursType.direct: 'Pour entrer dans la Police.',
    ConcoursType.professionnel:
        'Pour les policiers en activité qui veulent changer de corps.',
  };

  @override
  Widget build(BuildContext context) => _SideBySide(children: [
        for (final type in [ConcoursType.direct, ConcoursType.professionnel])
          StudyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTitle(type.label),
                const SizedBox(height: 4),
                Text(_who[type]!,
                    style: TextStyle(color: AppTheme.muted, height: 1.4)),
                const SizedBox(height: 12),
                for (final cycle in type.corps)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(Icons.check, size: 18, color: AppTheme.accent),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text(cycle.label,
                                style: TextStyle(color: AppTheme.ink))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ]);
}

/// Ce que fait chacun, étape par étape, pour choisir entre les deux profils.
class ProfileSteps extends StatelessWidget {
  const ProfileSteps(
      {super.key, required this.onCandidate, required this.onTrainer});

  final VoidCallback onCandidate;
  final VoidCallback onTrainer;

  @override
  Widget build(BuildContext context) => _SideBySide(children: [
        _steps(
            'Vous êtes candidat',
            const [
              'Indiquez votre nom, le concours et le corps préparés.',
              'Apprenez avec les cours, puis vérifiez-vous avec les quiz.',
              'Composez un examen blanc et suivez vos progrès.',
            ],
            'Commencer ma préparation',
            onCandidate),
        _steps(
            'Vous êtes formateur',
            const [
              'Présentez-vous et déposez votre demande.',
              'L\'administrateur l\'examine et la valide.',
              'Publiez vos formations et acceptez vos membres.',
            ],
            'Déposer ma demande',
            onTrainer),
      ]);

  Widget _steps(
          String title, List<String> steps, String action, VoidCallback open) =>
      StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardTitle(title),
            const SizedBox(height: 8),
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text('${index + 1}',
                          style: TextStyle(
                              color: AppTheme.accent,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                        child: Text(step,
                            style:
                                TextStyle(color: AppTheme.ink, height: 1.4))),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: open, child: Text(action)),
          ],
        ),
      );
}

/// Réponses aux questions qui décident d'une inscription.
class CommonQuestions extends StatelessWidget {
  const CommonQuestions({super.key});

  static const _answers = {
    'Est-ce gratuit ?':
        'Créer son parcours est gratuit. Certains contenus sont marqués '
            '« Premium » et un formateur peut fixer le prix de sa formation : '
            'vous voyez le montant avant de payer.'
            '${kPublicTest ? ' Dans cette version de test, tous les contenus sont ouverts et '
                'aucun paiement n\'est demandé.' : ''}',
    'Comment suivre un formateur ?':
        'Choisissez-le dans la liste « Nos formateurs » et envoyez-lui une '
            'demande. S\'il l\'accepte, vous devenez l\'un de ses membres. '
            'Vous pouvez arrêter de le suivre quand vous voulez.',
    'Puis-je réviser sans formateur ?':
        'Oui. Les cours, les quiz et les examens blancs se font seul, à votre '
            'rythme. Un formateur est un accompagnement en plus.',
    'Est-ce le site officiel du concours ?':
        'Non. PRECO-POL aide à se préparer. Les dates, les conditions et '
            'l\'inscription au concours sont fixées par les communiqués '
            'officiels : lisez-les toujours avant de déposer votre dossier.',
  };

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final MapEntry(key: question, value: answer)
                in _answers.entries)
              ExpansionTile(
                shape: const Border(),
                title: Text(question,
                    style: TextStyle(
                        color: AppTheme.ink, fontWeight: FontWeight.w600)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(answer,
                      style: TextStyle(color: AppTheme.muted, height: 1.5)),
                ],
              ),
          ],
        ),
      );
}

/// Deux cartes côte à côte sur ordinateur, l'une sous l'autre sur téléphone.
class _SideBySide extends StatelessWidget {
  const _SideBySide({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: children)
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    for (final child in children) Expanded(child: child)
                  ],
                ),
              ),
      );
}
