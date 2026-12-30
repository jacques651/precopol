import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'ai_settings_screen.dart';
import 'join_formation_screen.dart';
import 'trainer_application_screen.dart';
import 'knowledge_base_screen.dart';
import 'progress_screen.dart';

/// Regroupe les fonctions secondaires (registre & paramètres) pour garder
/// l'accueil épuré : progression, ressources, formation, espace pro, réglages.
class OutilsScreen extends StatelessWidget {
  const OutilsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F7),
      appBar: AppBar(title: const Text('Outils de gestion')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _tile(
            context,
            icon: Icons.insights_outlined,
            color: AppTheme.success,
            title: 'Ma progression',
            subtitle: 'Taux de réussite par thème',
            onTap: () => _push(context, const ProgressScreen()),
          ),
          _tile(
            context,
            icon: Icons.menu_book_outlined,
            color: AppTheme.accent,
            title: 'Ressources',
            subtitle: 'Banque de textes et fiches',
            onTap: () => _push(context, const KnowledgeBaseScreen()),
          ),
          _tile(
            context,
            icon: Icons.co_present_outlined,
            color: Colors.indigo,
            title: 'Formation de formateur',
            subtitle: 'Rejoindre une formation avec un code',
            onTap: () => _push(context, const JoinFormationScreen()),
          ),
          _tile(
            context,
            icon: Icons.tune,
            color: AppTheme.navy,
            title: 'Mon concours',
            subtitle: 'Type et corps préparés',
            onTap: () => _changeProfile(context, state),
          ),
          _tile(
            context,
            icon: Icons.settings_outlined,
            color: Colors.blueGrey,
            title: 'Réglages IA',
            subtitle: 'Modèle et clé de l\'assistant',
            onTap: () => _push(context, const AiSettingsScreen()),
          ),
          const Divider(height: 24),
          _trainerEntry(context, state),
          _tile(
            context,
            icon: Icons.logout,
            color: AppTheme.danger,
            title: 'Se déconnecter',
            subtitle: 'Changer d\'identité / de profil',
            onTap: () => _logout(context, state),
          ),
        ],
      ),
    );
  }

  Widget _trainerEntry(BuildContext context, AppState state) {
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    return FutureBuilder<TrainerApplication?>(
      future: TrainerApplicationRepository().latest(user.id),
      builder: (context, snapshot) {
        final application = snapshot.data;
        final approved =
            application?.status == 'APPROVED' && application?.code != null;
        if (approved) {
          return _tile(
            context,
            icon: Icons.login,
            color: AppTheme.success,
            title: 'Ouvrir mon espace formateur',
            subtitle: 'Accès activé par l’administration',
            onTap: () async {
              await state.enterFormateur(
                name: application!.name,
                code: application.code!,
              );
              if (context.mounted) {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
            },
          );
        }
        return _tile(
          context,
          icon: application?.status == 'PENDING'
              ? Icons.hourglass_top_outlined
              : Icons.school_outlined,
          color: AppTheme.navy,
          title: application?.status == 'PENDING'
              ? 'Ma demande formateur'
              : 'Devenir formateur',
          subtitle: application?.status == 'PENDING'
              ? 'En attente de validation administrative'
              : 'Déposer ou suivre ma demande',
          onTap: () => _push(context, const TrainerApplicationScreen()),
        );
      },
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }

  Future<void> _push(BuildContext context, Widget screen) {
    return Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // ---------------------------------------------------------------------------
  // Changer de concours
  // ---------------------------------------------------------------------------
  Future<void> _changeProfile(BuildContext context, AppState st) async {
    var type = st.concoursType ?? ConcoursType.professionnel;
    var cycle = st.cycle ?? Cycle.officier;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Mon concours'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ConcoursType>(
                initialValue: type,
                decoration: const InputDecoration(
                    labelText: 'Type', border: OutlineInputBorder()),
                items: ConcoursType.values
                    .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)))
                    .toList(),
                onChanged: (v) => setLocal(() {
                  type = v ?? type;
                  if (!type.corps.contains(cycle)) cycle = type.corps.first;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Cycle>(
                initialValue: cycle,
                decoration: const InputDecoration(
                    labelText: 'Corps', border: OutlineInputBorder()),
                items: type.corps
                    .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) => setLocal(() => cycle = v ?? cycle),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Valider')),
          ],
        ),
      ),
    );
    if (ok == true) await st.setProfile(cycle, type);
  }

  Future<void> _logout(BuildContext context, AppState state) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Se déconnecter'),
        content: const Text(
            'Ton profil sera effacé et tu reviendras à l\'identification. '
            'Tes données d\'entraînement restent sur l\'appareil.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok != true) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!context.mounted) return;
    await state.logout();
  }
}
