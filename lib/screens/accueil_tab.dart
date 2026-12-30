import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/trainer_application_repository.dart';

import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/header_banner.dart';
import '../widgets/pastel_tile.dart';
import 'aide_screen.dart';
import 'chat_screen.dart';
import 'concours_blanc_screen.dart';
import 'join_formation_screen.dart';
import 'outils_screen.dart';
import 'past_papers_screen.dart';
import 'progress_screen.dart';
import 'premium_screen.dart';
import 'quiz_setup_screen.dart';

/// Tableau de bord candidat centré sur le parcours métier PRECO-PN.
class AccueilTab extends StatelessWidget {
  const AccueilTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final cycle = state.cycle?.label ?? 'Parcours à définir';
    final type = state.concoursType?.label ?? 'Concours non configuré';
    final userName = state.userName?.trim().isNotEmpty == true
        ? state.userName!.trim()
        : 'Candidat';

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('PRECO-PN'),
        actions: <Widget>[
          _trainerNotification(context, state),
          IconButton(
            tooltip: 'Assistant',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => _push(context, const ChatScreen()),
          ),
          IconButton(
            tooltip: 'Outils',
            icon: const Icon(Icons.tune),
            onPressed: () => _push(context, const OutilsScreen()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: <Widget>[
          const HeaderBanner(
            title: 'PRECO-PN',
            tagline: 'La préparation au service de votre réussite',
            subtitle:
                'Parcours candidat gratuit et permanent, contextualisé par '
                'type de concours et cycle.',
          ),
          const SizedBox(height: 18),
          _overviewCard(
            context,
            userName: userName,
            type: type,
            cycle: cycle,
          ),
          const SizedBox(height: 16),
          _pillarsCard(),
          const SizedBox(height: 18),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.92,
            children: <Widget>[
              PastelTile(
                icon: Icons.quiz_outlined,
                title: 'Entraînement',
                subtitle: 'Quiz, QCM et pratique ciblée',
                color: AppTheme.success,
                onTap: () => _push(context, const QuizSetupScreen()),
              ),
              PastelTile(
                icon: Icons.assignment_outlined,
                title: 'Examens blancs',
                subtitle: 'Épreuves chronométrées par concours',
                color: AppTheme.danger,
                onTap: () => _push(context, const ConcoursBlancScreen()),
              ),
              PastelTile(
                icon: Icons.folder_open_outlined,
                title: 'Anciens sujets',
                subtitle: 'Annales et corrigés contextualisés',
                color: AppTheme.navy,
                onTap: () => _push(context, const PastPapersScreen()),
              ),
              PastelTile(
                icon: Icons.insights_outlined,
                title: 'Progression',
                subtitle: 'Résultats, suivi et points faibles',
                color: AppTheme.accent,
                onTap: () => _push(context, const ProgressScreen()),
              ),
              PastelTile(
                icon: Icons.workspace_premium_outlined,
                title: 'Premium autonome',
                subtitle: 'Plans et demande d’activation',
                color: AppTheme.accent,
                onTap: () => _push(context, const PremiumScreen()),
              ),
              PastelTile(
                icon: Icons.school_outlined,
                title: 'Formation encadrée',
                subtitle: 'Rejoindre une session avec un formateur',
                color: AppTheme.indigo,
                onTap: () => _push(context, const JoinFormationScreen()),
              ),
              PastelTile(
                icon: Icons.help_outline,
                title: 'Aide et guide',
                subtitle: 'Comprendre les parcours et les accès',
                color: Colors.blueGrey,
                onTap: () => _push(context, const AideScreen()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _trainerNotification(BuildContext context, AppState state) {
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    return FutureBuilder<TrainerApplication?>(
      future: TrainerApplicationRepository().latest(user.id),
      builder: (context, snapshot) {
        final application = snapshot.data;
        final approved =
            application?.status == 'APPROVED' && application?.code != null;
        if (!approved) return const SizedBox.shrink();
        return IconButton(
          tooltip: 'Votre accès formateur est activé',
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_active_outlined),
              Positioned(
                right: -2,
                top: -1,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppTheme.success,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
          onPressed: () async {
            await state.enterFormateur(
              name: application!.name,
              code: application.code!,
            );
          },
        );
      },
    );
  }

  Widget _overviewCard(
    BuildContext context, {
    required String userName,
    required String type,
    required String cycle,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.navy.withValues(alpha: 0.08)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppTheme.navy.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Bonjour $userName',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Votre compte candidat est gratuit, permanent et reste distinct '
            'du Premium comme des sessions de formation.',
            style: TextStyle(
              color: AppTheme.ink.withValues(alpha: 0.72),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _badge(Icons.flag_outlined, type, AppTheme.navy),
              _badge(Icons.shield_outlined, cycle, AppTheme.accent),
              _badge(
                  Icons.lock_open_outlined, 'Plan gratuit', AppTheme.success),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Text(
              'Objectif : apprendre, s’entraîner, s’évaluer, progresser, '
              'puis rejoindre une session encadrée si nécessaire.',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillarsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.navy.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Les 3 piliers PRECO-PN',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 12),
          _pillarRow(
            color: AppTheme.navy,
            title: 'Autoformation',
            description:
                'Programme, ressources, quiz, annales et examens blancs.',
          ),
          const SizedBox(height: 10),
          _pillarRow(
            color: AppTheme.accent,
            title: 'Formation encadrée',
            description: 'Session privée, validation, accompagnement humain.',
          ),
          const SizedBox(height: 10),
          _pillarRow(
            color: AppTheme.success,
            title: 'Communauté',
            description: 'Forum général séparé des espaces privés de session.',
          ),
        ],
      ),
    );
  }

  Widget _pillarRow({
    required Color color,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: const TextStyle(
                color: AppTheme.ink,
                height: 1.45,
              ),
              children: <InlineSpan>[
                TextSpan(
                  text: '$title : ',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                TextSpan(text: description),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _badge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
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
