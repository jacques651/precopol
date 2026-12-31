import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/payment_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/training_sync.dart';
import '../navigation/app_sections.dart';
import '../navigation/leave_space.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/app_shell.dart';
import '../widgets/header_banner.dart';
import '../widgets/page_body.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/theme_mode_button.dart';
import '../widgets/tile_grid.dart';
import 'main_scaffold.dart';
import 'section_hub_screen.dart';
import 'trainer_sessions_screen.dart';

/// Espace Formateur : accueil et trois groupes d'outils.
class FormateurHomeScreen extends StatelessWidget {
  const FormateurHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => SectionScaffold(
        sections: trainerSections,
        pages: const [
          _TrainerDashboard(),
          SectionHubScreen(
              section: 1, tagline: 'Sujets, contenus et aide à la correction'),
          SectionHubScreen(
              section: 2, tagline: 'Sessions, inscrits, paiements et admis'),
          SectionHubScreen(
              section: 3, tagline: 'Échanges et bannières de votre centre'),
        ],
      );
}

class _TrainerDashboard extends StatefulWidget {
  const _TrainerDashboard();

  @override
  State<_TrainerDashboard> createState() => _TrainerDashboardState();
}

class _TrainerDashboardState extends State<_TrainerDashboard> {
  final ParticipantRepository _participants = ParticipantRepository();
  final FormationParticipantRepository _enrollments =
      FormationParticipantRepository();
  final PaymentRepository _payments = PaymentRepository();
  final SettingsRepository _settings = SettingsRepository();

  int _nbParticipants = 0;
  int _nbAdmis = 0;
  double _paid = 0;
  int _pendingEnrollments = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Relit les chiffres à chaque retour d'une page.
    ShellNav.instance.addListener(_loadStats);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadStats();
    });
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_loadStats);
    super.dispose();
  }

  /// Affiche d'abord la copie locale, puis les nouveautés du serveur.
  Future<void> _loadStats() async {
    await _readStats();
    if (await TrainingSync.instance.pull() && mounted) await _readStats();
  }

  Future<void> _readStats() async {
    try {
      final appState = context.read<AppState>();
      List participants;
      ({double paid, double total}) totals;
      var pendingEnrollments = 0;

      if (appState.isAdmin) {
        participants = await _participants.all();
        totals = await _payments.totals();
      } else {
        final code = await _settings.currentFormateurCode();
        if (code == null || code.trim().isEmpty) {
          participants = const [];
          totals = (paid: 0.0, total: 0.0);
        } else {
          participants = await _participants.allForFormateurCode(code);
          totals = await _payments.totalsForFormateurCode(code);
          pendingEnrollments =
              await _enrollments.pendingCountForFormateur(code);
        }
      }

      if (!mounted) return;
      setState(() {
        _nbParticipants = participants.length;
        _nbAdmis = participants.where((p) => p.admitted).length;
        _paid = totals.paid;
        _pendingEnrollments = pendingEnrollments;
        _loading = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('formateur_home_screen', error, stackTrace);
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AppState>().formateurName;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Accueil'),
        actions: [
          IconButton(
            tooltip: 'Demandes d’intégration',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      const TrainerSessionsScreen(openFirstPending: true),
                ),
              );
              _loadStats();
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_none_outlined),
                if (_pendingEnrollments > 0)
                  Positioned(
                    right: -7,
                    top: -7,
                    child: Container(
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                          color: AppTheme.dangerFill, shape: BoxShape.circle),
                      child: Text(
                        _pendingEnrollments > 9 ? '9+' : '$_pendingEnrollments',
                        style: const TextStyle(
                            color: AppTheme.onFill,
                            fontSize: 9,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: _loadStats,
          ),
          if (!ShellScope.hasSidebarOf(context)) const ThemeModeButton(),
          IconButton(
            tooltip: 'Quitter',
            icon: const Icon(Icons.logout),
            onPressed: () =>
                confirmLeaveSpace(context, context.read<AppState>()),
          ),
        ],
      ),
      body: PageBody(
        child: RefreshIndicator(
          onRefresh: _loadStats,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              HeaderBanner(
                title: name.isEmpty ? 'Mon centre' : name,
                tagline: 'Espace formateur',
              ),
              const SizedBox(height: 16),
              TileGrid(
                children: [
                  PastelTile(
                    icon: Icons.people_alt_outlined,
                    title: '$_nbParticipants',
                    subtitle: 'Participants',
                    titleFontSize: 20,
                    onTap: () => _openTool('participants'),
                  ),
                  PastelTile(
                    icon: Icons.emoji_events_outlined,
                    title: '$_nbAdmis',
                    subtitle: 'Admis',
                    titleFontSize: 20,
                    onTap: () => _openTool('admis'),
                  ),
                  PastelTile(
                    icon: Icons.payments_outlined,
                    title: _loading ? '·' : '${_paid.toStringAsFixed(0)} F',
                    subtitle: 'Encaissé',
                    titleFontSize: 20,
                    onTap: () => _openTool('paiements'),
                  ),
                  PastelTile(
                    icon: Icons.pending_actions_outlined,
                    title: '$_pendingEnrollments',
                    subtitle: 'Demandes à valider',
                    titleFontSize: 20,
                    onTap: () => _openTool('sessions'),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text('Accès rapide',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink)),
              const SizedBox(height: 12),
              TileGrid(
                children: [
                  for (final id in const ['sujets', 'sessions', 'banque'])
                    _toolTile(id),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Retrouve un outil du menu : (rubrique, outil).
  (int, NavItem) _tool(String id) {
    for (var i = 0; i < trainerSections.length; i++) {
      for (final item in trainerSections[i].items) {
        if (item.id == id) return (i, item);
      }
    }
    throw ArgumentError.value(id, 'id', 'outil absent du menu');
  }

  void _openTool(String id) {
    final (section, item) = _tool(id);
    ShellNav.instance.open(item, section: section);
  }

  Widget _toolTile(String id) {
    final (_, item) = _tool(id);
    return PastelTile(
      icon: item.icon,
      title: item.label,
      subtitle: item.subtitle,
      onTap: () => _openTool(id),
    );
  }
}
