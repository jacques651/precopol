import '../utils/app_logger.dart';
// formateur_home_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/payment_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/pastel_tile.dart';
import '../widgets/header_banner.dart';
import '../widgets/offline_banner.dart';
import 'admis_screen.dart';
import 'ads_screen.dart';
import 'chat_screen.dart';
import 'trainer_sessions_screen.dart';
import 'groups_screen.dart';
import 'knowledge_base_screen.dart';
import 'mock_exam_admin_screen.dart';
import 'participants_screen.dart';
import 'payments_screen.dart';

/// Espace Formateur — épuré : en-tête + 3 mini-stats + grille d'outils.
class FormateurHomeScreen extends StatefulWidget {
  const FormateurHomeScreen({super.key});

  @override
  State<FormateurHomeScreen> createState() => _FormateurHomeScreenState();
}

class _FormateurHomeScreenState extends State<FormateurHomeScreen> {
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadStats();
    });
  }

  Future<void> _loadStats() async {
    if (mounted) setState(() => _loading = true);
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

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _loadStats();
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Quitter l\'espace'),
        content: const Text(
            'Tu reviendras à l\'espace candidat. Tes données restent '
            'enregistrées.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Quitter')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    await context.read<AppState>().switchToCandidat();
  }

  @override
  Widget build(BuildContext context) {
    final name = context.watch<AppState>().formateurName;
    final tools = <Map<String, dynamic>>[
      {
        'icon': Icons.post_add_outlined,
        'title': 'Sujets',
        'sub': 'Proposer / traiter',
        'color': AppTheme.navy,
        'screen': const MockExamAdminScreen(),
      },
      {
        'icon': Icons.workspace_premium_outlined,
        'title': 'Sessions',
        'sub': 'Créer · valider · clôturer',
        'color': Colors.indigo,
        'screen': const TrainerSessionsScreen(),
      },
      {
        'icon': Icons.people_alt_outlined,
        'title': 'Participants',
        'sub': 'Gérer les inscrits',
        'color': AppTheme.success,
        'screen': const ParticipantsScreen(),
      },
      {
        'icon': Icons.payments_outlined,
        'title': 'Paiements',
        'sub': 'Suivi financier',
        'color': Colors.orange,
        'screen': const PaymentsScreen(),
      },
      {
        'icon': Icons.menu_book_outlined,
        'title': 'Banque',
        'sub': 'Textes & fiches',
        'color': AppTheme.accent,
        'screen': const KnowledgeBaseScreen(),
      },
      {
        'icon': Icons.smart_toy_outlined,
        'title': 'Assistant IA',
        'sub': 'Aide à la correction',
        'color': Colors.purple,
        'screen': const ChatScreen(),
      },
      {
        'icon': Icons.forum_outlined,
        'title': 'Forum',
        'sub': 'Échanges',
        'color': Colors.blue,
        'screen': const GroupsScreen(),
      },
      {
        'icon': Icons.emoji_events_outlined,
        'title': 'Admis',
        'sub': 'Liste des reçus',
        'color': Colors.amber.shade700,
        'screen': const AdmisScreen(),
      },
      {
        'icon': Icons.campaign_outlined,
        'title': 'Publicité',
        'sub': 'Bannières',
        'color': Colors.pink,
        'screen': const AdsScreen(),
      },
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F7),
      appBar: AppBar(
        title: const Text('Espace Formateur'),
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
                          color: AppTheme.danger, shape: BoxShape.circle),
                      child: Text(
                        _pendingEnrollments > 9 ? '9+' : '$_pendingEnrollments',
                        style: const TextStyle(
                            color: Colors.white,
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
          IconButton(
            tooltip: 'Quitter',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      bottomNavigationBar: const OfflineBanner(),
      body: RefreshIndicator(
        onRefresh: _loadStats,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            HeaderBanner(
              title: name.isEmpty ? 'Mon centre' : name,
              tagline: 'Espace Formateur',
              subtitle: 'Gérer participants, sujets et formations',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _stat('$_nbParticipants', 'Participants', AppTheme.success),
                const SizedBox(width: 10),
                _stat('$_nbAdmis', 'Admis', Colors.amber.shade700),
                const SizedBox(width: 10),
                _stat(_loading ? '—' : '${_paid.toStringAsFixed(0)} F',
                    'Encaissé', AppTheme.accent),
              ],
            ),
            const SizedBox(height: 18),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 0.90,
              children: [
                for (final t in tools)
                  PastelTile(
                    icon: t['icon'] as IconData,
                    title: t['title'] as String,
                    subtitle: t['sub'] as String,
                    color: t['color'] as Color,
                    onTap: () => _open(t['screen'] as Widget),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, String label, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            children: [
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        ),
      );
}
