import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/training_sync.dart';
import '../models/open_training.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import '../widgets/tile_grid.dart';
import '../widgets/training_card.dart';
import 'coming_soon_screen.dart';
import 'group_chat_screen.dart';
import 'join_formation_screen.dart';
import 'open_training_screen.dart';
import 'training_documents_screen.dart';
import 'training_payments_screen.dart';

/// Formations du candidat : celles qu'il suit, celles qu'il peut demander, puis
/// celles qui sont terminées.
class TrainingHubScreen extends StatefulWidget {
  const TrainingHubScreen({super.key});
  @override
  State<TrainingHubScreen> createState() => _TrainingHubScreenState();
}

class _TrainingHubScreenState extends State<TrainingHubScreen> {
  final _settings = SettingsRepository();
  final _repo = CandidateTrainingRepository();
  List<CandidateTraining> _items = const [];
  List<OpenTraining> _open = const [];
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
    await _readOpen();
  }

  /// Le catalogue demande Internet : hors ligne, la rubrique ne change pas.
  Future<void> _readOpen() async {
    final service = AccountService.instance;
    if (service == null || !mounted) return;
    if (context.read<AppState>().account == null) {
      setState(() => _open = const []);
      return;
    }
    try {
      final open = await service.openTrainings();
      if (mounted) setState(() => _open = open);
    } on AccountException {
      return;
    }
  }

  Future<void> _reload() async {
    await TrainingSync.instance.pull(force: true);
    if (mounted) await _read();
    await _readOpen();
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

  Future<void> _see(OpenTraining training) async {
    final requested = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => OpenTrainingScreen(training: training)));
    if (requested == true) await _load();
  }

  void _openPage(CandidateTraining item, String id, IconData icon, String label,
          {required WidgetBuilder builder}) =>
      ShellNav.instance.open(
        NavItem(
          id: '$id-${item.formation.id}',
          icon: icon,
          label: label,
          subtitle: '',
          builder: builder,
        ),
        section: 3,
      );

  /// Les échanges d'une formation se trouvent avec elle.
  void _openGroup(CandidateTraining item) => _openPage(
        item,
        'groupe',
        Icons.groups_outlined,
        'Groupe de la formation',
        builder: (_) => GroupChatScreen(
          sessionId: item.formation.id,
          sessionName: item.formation.name,
          leads: false,
          canWrite:
              item.enrollment.canUsePrivateSpace && !item.formation.isReadOnly,
        ),
      );

  void _openDocuments(CandidateTraining item) => _openPage(
        item,
        'documents',
        Icons.folder_open_outlined,
        'Documents du formateur',
        builder: (_) => TrainingDocumentsScreen(
          sessionId: item.formation.id,
          sessionName: item.formation.name,
          leads: false,
        ),
      );

  void _openPayments(CandidateTraining item) => _openPage(
        item,
        'paiements',
        Icons.payments_outlined,
        'Mes paiements',
        builder: (_) => TrainingPaymentsScreen(training: item),
      );

  bool get _online => AccountService.instance != null;

  Widget _card(CandidateTraining item) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TrainingCard(
          training: item,
          onOpenGroup: _online ? () => _openGroup(item) : null,
          onOpenDocuments: _online ? () => _openDocuments(item) : null,
          onOpenPayments: _online ? () => _openPayments(item) : null,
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

  Widget _openCard(OpenTraining training) {
    final dates = period(training.startsOn, training.endsOn);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(training.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.ink)),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                  [
                    if ((training.center ?? '').isNotEmpty) training.center!,
                    if (dates != null) dates,
                  ].join(' · '),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
            ),
            Text(OpenTrainingScreen.price(training),
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: AppTheme.ink)),
            const SizedBox(height: 8),
            OutlinedButton(
                style: const ButtonStyle(
                    minimumSize: WidgetStatePropertyAll(Size.fromHeight(40))),
                onPressed: () => _see(training),
                child: const Text('Voir')),
          ],
        ),
      ),
    );
  }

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
                    if (_open.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const CardTitle('Autres formations ouvertes'),
                      const SizedBox(height: 12),
                      TileGrid(tileHeight: 218, children: [
                        for (final item in _open) _openCard(item),
                      ]),
                    ],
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
