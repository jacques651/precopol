import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/training_sync.dart';
import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import 'coming_soon_screen.dart';
import 'join_formation_screen.dart';

/// Mes formations : toutes les demandes, sessions actives et archives.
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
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
                ? const ComingSoonScreen(title: 'Demander une session')
                : const JoinFormationScreen()));
    await _load();
  }

  /// Les échanges d'une formation se trouvent avec elle.
  Widget _groups() {
    final item = candidateSections[3].items.first;
    return Card(
      child: ListTile(
        leading: Icon(item.icon, color: AppTheme.accent),
        title: Text(item.label,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(item.caption),
        trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
        onTap: () => ShellNav.instance.open(item, section: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Formations')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _join,
            icon: const Icon(Icons.add),
            label: const Text('Demander une session')),
        body: PageBody(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                        children: [
                          Text('Demandes, formations actives et terminées',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primary)),
                          const SizedBox(height: 12),
                          if (_items.isEmpty)
                            const Card(
                                child: Padding(
                                    padding: EdgeInsets.all(18),
                                    child: Text(
                                        'Vous ne suivez encore aucune formation. Votre compte candidat reste indépendant.'))),
                          for (final item in _items)
                            Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                    leading: Icon(Icons.school_outlined,
                                        color: AppTheme.primary),
                                    title: Text(item.formation.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    subtitle: Text(
                                        '${item.enrollment.enrollmentStatus.label} · ${item.enrollment.accessStatus.label}'),
                                    trailing: AccountService.instance != null &&
                                            item.enrollment.enrollmentStatus ==
                                                TrainingEnrollmentStatus.pending
                                        ? TextButton(
                                            onPressed: () => _cancel(item),
                                            child: const Text('Annuler'))
                                        : Chip(
                                            label: Text(item.formation
                                                .sessionStatus.label)))),
                          const SizedBox(height: 8),
                          _groups(),
                        ]))),
      );
}
