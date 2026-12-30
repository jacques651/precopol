import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/formation_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Pilotage métier des sessions par un formateur ou un administrateur.
class TrainerSessionsScreen extends StatefulWidget {
  const TrainerSessionsScreen({super.key, this.openFirstPending = false});

  final bool openFirstPending;

  @override
  State<TrainerSessionsScreen> createState() => _TrainerSessionsScreenState();
}

class _TrainerSessionsScreenState extends State<TrainerSessionsScreen> {
  final _formations = FormationRepository();
  final _enrollments = FormationParticipantRepository();
  final _settings = SettingsRepository();
  List<Formation> _sessions = const [];
  bool _loading = true;
  String? _formateurCode;
  bool _openedPendingRequest = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final code = state.isAdmin ? null : await _settings.currentFormateurCode();
    final sessions = state.isAdmin
        ? await _formations.all()
        : (code == null
            ? <Formation>[]
            : await _formations.allForFormateur(code));
    if (!mounted) return;
    setState(() {
      _formateurCode = code;
      _sessions = sessions;
      _loading = false;
    });
    if (widget.openFirstPending && !_openedPendingRequest && code != null) {
      final formationId =
          await _enrollments.firstPendingFormationIdForFormateur(code);
      Formation? session;
      for (final item in sessions) {
        if (item.id == formationId) {
          session = item;
          break;
        }
      }
      if (mounted && session != null) {
        _openedPendingRequest = true;
        await _review(session);
      }
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    var type = ConcoursType.professionnel;
    var cycle = Cycle.officier;
    var fee = 0.0;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nouvelle session'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                  controller: name,
                  onChanged: (_) => setDialogState(() {}),
                  decoration:
                      const InputDecoration(labelText: 'Nom de la session')),
              DropdownButtonFormField<ConcoursType>(
                initialValue: type,
                decoration:
                    const InputDecoration(labelText: 'Type de concours'),
                items: ConcoursType.values
                    .map((item) =>
                        DropdownMenuItem(value: item, child: Text(item.label)))
                    .toList(),
                onChanged: (value) => setDialogState(() {
                  type = value ?? type;
                  if (!type.corps.contains(cycle)) cycle = type.corps.first;
                }),
              ),
              DropdownButtonFormField<Cycle>(
                initialValue: cycle,
                decoration: const InputDecoration(labelText: 'Cycle ciblé'),
                items: type.corps
                    .map((item) =>
                        DropdownMenuItem(value: item, child: Text(item.label)))
                    .toList(),
                onChanged: (value) =>
                    setDialogState(() => cycle = value ?? cycle),
              ),
              TextFormField(
                initialValue: '0',
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Frais de session (FCFA)'),
                onChanged: (value) {
                  fee = double.tryParse(value.replaceAll(',', '.')) ?? 0;
                  setDialogState(() {});
                },
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annuler')),
            FilledButton(
              onPressed: name.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Créer en brouillon'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || _formateurCode == null) return;
    await _formations.create(
      formateurCode: _formateurCode!,
      name: name.text,
      concoursType: type.code,
      cycle: cycle.code,
      feeAmount: fee,
    );
    await _load();
  }

  Future<void> _transition(
      Formation session, TrainingSessionStatus next) async {
    try {
      await _formations.setSessionStatus(session.id, next);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', ''))));
      }
    }
  }

  Future<void> _review(Formation session) async {
    final entries = await _enrollments.enrollmentDetails(session.id);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          children: [
            Text('Demandes : ${session.name}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            if (entries.isEmpty) const Text('Aucune demande pour le moment.'),
            for (final entry in entries)
              Card(
                child: ListTile(
                  title: Text(entry.participant.name),
                  subtitle: Text(entry.enrollment.enrollmentStatus.label),
                  trailing: entry.enrollment.enrollmentStatus ==
                          TrainingEnrollmentStatus.pending
                      ? Wrap(spacing: 4, children: [
                          IconButton(
                            tooltip: 'Refuser',
                            onPressed: () async {
                              await _enrollments.reviewEnrollment(
                                  enrollmentId: entry.enrollment.id,
                                  approved: false);
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                              await _review(session);
                            },
                            icon: Icon(Icons.close, color: AppTheme.danger),
                          ),
                          IconButton(
                            tooltip: 'Valider',
                            onPressed: () async {
                              await _enrollments.reviewEnrollment(
                                  enrollmentId: entry.enrollment.id,
                                  approved: true);
                              if (sheetContext.mounted) {
                                Navigator.pop(sheetContext);
                              }
                              await _review(session);
                            },
                            icon: Icon(Icons.check, color: AppTheme.success),
                          ),
                        ])
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  TrainingSessionStatus? _next(TrainingSessionStatus status) =>
      switch (status) {
        TrainingSessionStatus.draft => TrainingSessionStatus.open,
        TrainingSessionStatus.open => TrainingSessionStatus.active,
        TrainingSessionStatus.active => TrainingSessionStatus.closed,
        TrainingSessionStatus.closed => TrainingSessionStatus.archived,
        TrainingSessionStatus.archived => null,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sessions encadrées')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _formateurCode == null ? null : _create,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle session'),
      ),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Text('Piloter les sessions',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary)),
                    const SizedBox(height: 6),
                    const Text(
                        'Créez, ouvrez et clôturez les sessions. Les demandes sont validées une par une.'),
                    const SizedBox(height: 18),
                    if (_sessions.isEmpty)
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(18),
                              child: Text(
                                  'Aucune session. Créez un brouillon puis ouvrez les inscriptions.'))),
                    for (final session in _sessions) _card(session),
                  ],
                )),
    );
  }

  Widget _card(Formation session) {
    final next = _next(session.sessionStatus);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(session.name,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              '${ConcoursTypeX.fromCode(session.concoursType).short} · ${session.cycle == null ? 'Tous cycles' : CycleX.fromCode(session.cycle!).label}'),
          const SizedBox(height: 10),
          Chip(label: Text(session.sessionStatus.label)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                onPressed: () => _review(session),
                icon: const Icon(Icons.how_to_reg_outlined),
                label: const Text('Demandes')),
            if (next != null)
              FilledButton.icon(
                  onPressed: () => _transition(session, next),
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(next.label)),
          ]),
        ]),
      ),
    );
  }
}
