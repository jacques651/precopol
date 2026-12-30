import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/page_body.dart';
import 'ai_settings_screen.dart';
import 'aide_screen.dart';
import 'chat_screen.dart';
import 'coming_soon_screen.dart';
import 'premium_screen.dart';
import 'trainer_application_screen.dart';

/// Mon compte : assistant, Premium, aide, réglages et espace formateur.
class OutilsScreen extends StatelessWidget {
  const OutilsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Mon compte')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _tile(
            context,
            icon: Icons.smart_toy_outlined,
            title: 'Assistant',
            subtitle: 'Poser une question sur le programme',
            onTap: () => _push(context, const ChatScreen()),
          ),
          _tile(
            context,
            icon: Icons.workspace_premium_outlined,
            title: 'Premium autonome',
            subtitle: kPublicTest
                ? 'Bientôt disponible'
                : 'Offres et demande d\'activation',
            onTap: () => _push(
                context,
                kPublicTest
                    ? const ComingSoonScreen(title: 'Premium autonome')
                    : const PremiumScreen()),
          ),
          _tile(
            context,
            icon: Icons.help_outline,
            title: 'Aide et guide',
            subtitle: 'Comprendre les parcours, les accès et les règles',
            onTap: () => _push(context, const AideScreen()),
          ),
          const Divider(height: 24),
          const _AppearanceTile(),
          _tile(
            context,
            icon: Icons.tune,
            title: 'Mon concours',
            subtitle: 'Type et corps préparés',
            onTap: () => _changeProfile(context, state),
          ),
          _tile(
            context,
            icon: Icons.settings_outlined,
            title: 'Réglages IA',
            subtitle: 'Modèle et clé de l\'assistant',
            onTap: () => _push(context, const AiSettingsScreen()),
          ),
          const Divider(height: 24),
          if (!kPublicTest) _trainerEntry(context, state),
          _tile(
            context,
            icon: Icons.logout,
            color: AppTheme.danger,
            title: 'Se déconnecter',
            subtitle: 'Changer d\'identité / de profil',
            onTap: () => _logout(context, state),
          ),
        ],
      )),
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
    Color? color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      color: AppTheme.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppTheme.border),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.tint,
          child: Icon(icon, color: color ?? AppTheme.accent),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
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
              style: FilledButton.styleFrom(
                  backgroundBuilder: AppTheme.plainBackground,
                  backgroundColor: AppTheme.dangerFill),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Se déconnecter')),
        ],
      ),
    );
    if (ok != true) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!context.mounted) return;
    // Sinon « Mon compte » resterait affiché par-dessus la page de démarrage.
    Navigator.of(context).popUntil((route) => route.isFirst);
    await state.logout();
  }
}

/// Choix du mode clair, sombre ou identique à celui de l'appareil.
class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile();

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Apparence',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('Auto')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Clair')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Sombre')),
                ],
                selected: {ThemeController.instance.mode},
                onSelectionChanged: (value) =>
                    ThemeController.instance.setMode(value.first),
              ),
            ],
          ),
        ),
      );
}
