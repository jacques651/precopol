import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/training_sync.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/training_card.dart';
import 'coming_soon_screen.dart';
import 'group_chat_screen.dart';
import 'join_formation_screen.dart';

/// Formations du candidat : celles qu'il suit, puis celles qui sont terminées.
class TrainingHubScreen extends StatefulWidget {
  const TrainingHubScreen({super.key});
  @override
  State<TrainingHubScreen> createState() => _TrainingHubScreenState();
}

class _TrainingHubScreenState extends State<TrainingHubScreen> {
  final _settings = SettingsRepository();
  final _repo = CandidateTrainingRepository();
  List<CandidateTraining> _items = const [];
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    // L'onglet reste en mémoire : relit les réponses du formateur.
    ShellNav.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    await _read();
    if (await TrainingSync.instance.pull() && mounted) await _read();
  }

  Future<void> _reload() async {
    await TrainingSync.instance.pull(force: true);
    if (mounted) await _read();
  }

  Future<void> _cancel(CandidateTraining item) async {
    try {
      await FormationParticipantRepository()
          .cancelEnrollment(item.enrollment.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$error'.replaceFirst('Bad state: ', ''))));
      }
    }
    if (mounted) await _read();
  }

  Future<void> _read() async {
    final state = context.read<AppState>();
    var items = <CandidateTraining>[];
    try {
      final id = state.hasServer
          ? state.account?.id
          : await _settings.get('participant_self_id');
      if (id != null) items = await _repo.allForParticipant(id);
    } catch (error, stackTrace) {
      logRecoverableError('training_hub_screen', error, stackTrace);
    }
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _join() async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => kPublicTest
                ? const ComingSoonScreen(title: 'Rejoindre une formation')
                : const JoinFormationScreen()));
    await _load();
  }

  /// Les échanges d'une formation se trouvent avec elle.
  void _openGroup(CandidateTraining item) => ShellNav.instance.open(
        NavItem(
          id: 'groupe-${item.formation.id}',
          icon: Icons.groups_outlined,
          label: 'Groupe de la formation',
          subtitle: '',
          builder: (_) => GroupChatScreen(
            sessionId: item.formation.id,
            sessionName: item.formation.name,
            leads: false,
            canWrite: item.enrollment.canUsePrivateSpace &&
                !item.formation.isReadOnly,
          ),
        ),
        section: 3,
      );

  Widget _card(CandidateTraining item) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TrainingCard(
          training: item,
          onOpenGroup:
              AccountService.instance == null ? null : () => _openGroup(item),
          onCancel: () => _cancel(item),
        ),
      );

  Widget _joinCard() => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTitle('Rejoindre une formation'),
            const SizedBox(height: 8),
            Text(
                'Demandez le code de la session à votre formateur. Il valide '
                'ensuite votre inscription.',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
            const SizedBox(height: 14),
            FilledButton(onPressed: _join, child: const Text('Saisir un code')),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final current = _items.where((item) => !TrainingCard.isPast(item));
    final past = _items.where(TrainingCard.isPast);
    return Scaffold(
      appBar: AppBar(title: const Text('Formations')),
      body: PageBody.narrow(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _reload,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                  children: [
                    Text(
                        current.isEmpty
                            ? 'Une formation avec un formateur complète vos '
                                'révisions. Elle n\'est pas obligatoire.'
                            : 'Vos cours avec un formateur, en ligne ou en '
                                'centre.',
                        style: TextStyle(color: AppTheme.muted, height: 1.4)),
                    const SizedBox(height: 16),
                    for (final item in current) _card(item),
                    _joinCard(),
                    if (past.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const CardTitle('Terminées ou sans suite'),
                      const SizedBox(height: 12),
                      for (final item in past) _card(item),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
