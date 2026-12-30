import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/header_banner.dart';
import '../widgets/pastel_tile.dart';
import 'ai_generate_screen.dart';
import 'concours_blanc_screen.dart';
import 'flashcards_screen.dart';
import 'knowledge_base_screen.dart';
import 'past_papers_screen.dart';
import 'progress_screen.dart';
import 'quiz_setup_screen.dart';

/// Hub Autoformation PRECO-PN.
class BibliothequeTab extends StatelessWidget {
  const BibliothequeTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Autoformation')),
      backgroundColor: AppTheme.surface,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: <Widget>[
          const HeaderBanner(
            title: 'Autoformation',
            tagline: 'Votre parcours autonome',
            subtitle:
                'Cours, fiches, quiz, annales, examens blancs et outils IA '
                'restent organisés par type de concours et cycle.',
          ),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            childAspectRatio: 0.90,
            children: <Widget>[
              PastelTile(
                icon: Icons.menu_book_outlined,
                title: 'Banque de contenus',
                subtitle: 'Cours, fiches et documents',
                color: AppTheme.navy,
                onTap: () => _push(context, const KnowledgeBaseScreen()),
              ),
              PastelTile(
                icon: Icons.collections_bookmark_outlined,
                title: 'Fiches de révision',
                subtitle: 'Synthèses prêtes à relire',
                color: AppTheme.indigo,
                onTap: () => _push(context, const FlashcardsScreen()),
              ),
              PastelTile(
                icon: Icons.quiz_outlined,
                title: 'Quiz et QCM',
                subtitle: 'Pratique par thème et difficulté',
                color: AppTheme.success,
                onTap: () => _push(context, const QuizSetupScreen()),
              ),
              PastelTile(
                icon: Icons.fact_check_outlined,
                title: 'Examens blancs',
                subtitle: 'Simulations chronométrées',
                color: AppTheme.danger,
                onTap: () => _push(context, const ConcoursBlancScreen()),
              ),
              PastelTile(
                icon: Icons.description_outlined,
                title: 'Annales et corrigés',
                subtitle: 'Anciens sujets contextualisés',
                color: AppTheme.taupe,
                onTap: () => _push(context, const PastPapersScreen()),
              ),
              PastelTile(
                icon: Icons.auto_awesome_outlined,
                title: 'Génération IA',
                subtitle: 'Créer des exercices ou sujets',
                color: AppTheme.accent,
                onTap: () => _push(context, const AiGenerateScreen()),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.navy.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.insights_outlined, color: AppTheme.navy),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Suivez vos résultats et votre progression pour alimenter '
                    'vos recommandations.',
                    style: TextStyle(
                      color: AppTheme.ink.withValues(alpha: 0.75),
                      height: 1.35,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _push(context, const ProgressScreen()),
                  child: const Text('Voir'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}
