import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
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
    _load();
  }

  Future<void> _load() async {
    var items = <CandidateTraining>[];
    try {
      final id = await _settings.get('participant_self_id');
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
                : ListView(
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
                                  trailing: Chip(
                                      label: Text(item
                                          .formation.sessionStatus.label)))),
                        const SizedBox(height: 8),
                        _groups(),
                      ])),
      );
}
