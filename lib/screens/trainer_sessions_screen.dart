import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/formation_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/training_sync.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../navigation/app_sections.dart';
import '../navigation/shell_nav.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/training_details_dialog.dart';
import 'admis_screen.dart';
import 'group_chat_screen.dart';
import 'participants_screen.dart';
import 'payments_screen.dart';
import 'training_documents_screen.dart';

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
    // Rubrique gardée en mémoire : relit la liste quand on y revient.
    ShellNav.instance.addListener(_read);
    _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_read);
    super.dispose();
  }

  /// Affiche d'abord la copie locale, puis les nouveautés du serveur.
  Future<void> _load() async {
    await _read();
    if (await TrainingSync.instance.pull() && mounted) await _read();
    if (mounted) await _openPending();
  }

  Future<void> _reload() async {
    await TrainingSync.instance.pull(force: true);
    if (mounted) await _read();
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error.toString().replaceFirst('Bad state: ', ''))));
  }

  Future<void> _read() async {
    if (!mounted) return;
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
  }

  Future<void> _openPending() async {
    final code = _formateurCode;
    if (widget.openFirstPending && !_openedPendingRequest && code != null) {
      final formationId =
          await _enrollments.firstPendingFormationIdForFormateur(code);
      Formation? session;
      for (final item in _sessions) {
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
    try {
      await _formations.create(
        formateurCode: _formateurCode!,
        name: name.text,
        concoursType: type.code,
        cycle: cycle.code,
        feeAmount: fee,
      );
    } catch (error) {
      _showError(error);
    }
    if (mounted) await _read();
  }

  Future<void> _transition(
      Formation session, TrainingSessionStatus next) async {
    try {
      await _formations.setSessionStatus(session.id, next);
    } catch (error) {
      _showError(error);
    }
    if (mounted) await _read();
  }

  Future<void> _decide(BuildContext sheetContext, Formation session,
      String enrollmentId, bool approved) async {
    try {
      await _enrollments.reviewEnrollment(
          enrollmentId: enrollmentId, approved: approved);
    } catch (error) {
      _showError(error);
    }
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    if (mounted) await _review(session);
  }

  Future<void> _withdraw(BuildContext sheetContext, Formation session,
      String enrollmentId, String name) async {
    final confirmed = await showDialog<bool>(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('Retirer l\'inscription'),
        content: Text('$name n\'aura plus accès à cette session.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retirer')),
        ],
      ),
    );
    if (confirmed == true && sheetContext.mounted) {
      await _decide(sheetContext, session, enrollmentId, false);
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
                            onPressed: () => _decide(sheetContext, session,
                                entry.enrollment.id, false),
                            icon: Icon(Icons.close, color: AppTheme.danger),
                          ),
                          IconButton(
                            tooltip: 'Valider',
                            onPressed: () => _decide(sheetContext, session,
                                entry.enrollment.id, true),
                            icon: Icon(Icons.check, color: AppTheme.success),
                          ),
                        ])
                      : entry.enrollment.isApproved
                          ? TextButton(
                              onPressed: () => _withdraw(sheetContext, session,
                                  entry.enrollment.id, entry.participant.name),
                              child: const Text('Retirer'))
                          : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDetails(Formation session) async {
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => TrainingDetailsDialog(session: session));
    if (saved == true && mounted) await _read();
  }

  void _openDocuments(Formation session) => ShellNav.instance.open(
        NavItem(
          id: 'documents-${session.id}',
          icon: Icons.folder_open_outlined,
          label: 'Documents du formateur',
          subtitle: '',
          builder: (_) => TrainingDocumentsScreen(
            sessionId: session.id,
            sessionName: session.name,
            leads: true,
          ),
        ),
        section: 1,
      );

  /// Liste limitée aux inscrits de cette formation.
  Widget _listButton(Formation session, String id, IconData icon, String label,
          Widget page) =>
      OutlinedButton.icon(
          style: _compact,
          onPressed: () => ShellNav.instance.open(
              NavItem(
                  id: '$id-${session.id}',
                  icon: icon,
                  label: label,
                  subtitle: '',
                  builder: (_) => page),
              section: 1),
          icon: Icon(icon),
          label: Text(label));

  void _openGroup(Formation session) => ShellNav.instance.open(
        NavItem(
          id: 'groupe-${session.id}',
          icon: Icons.groups_outlined,
          label: 'Groupe de la formation',
          subtitle: '',
          builder: (_) => GroupChatScreen(
            sessionId: session.id,
            sessionName: session.name,
            leads: true,
            canWrite: true,
          ),
        ),
        section: 1,
      );

  TrainingSessionStatus? _next(TrainingSessionStatus status) =>
      switch (status) {
        TrainingSessionStatus.draft => TrainingSessionStatus.open,
        TrainingSessionStatus.open => TrainingSessionStatus.active,
        TrainingSessionStatus.active => TrainingSessionStatus.closed,
        TrainingSessionStatus.closed => TrainingSessionStatus.archived,
        TrainingSessionStatus.archived => null,
      };

  static String _action(TrainingSessionStatus next) => switch (next) {
        TrainingSessionStatus.draft => 'Remettre en brouillon',
        TrainingSessionStatus.open => 'Ouvrir les inscriptions',
        TrainingSessionStatus.active => 'Démarrer la session',
        TrainingSessionStatus.closed => 'Clôturer la session',
        TrainingSessionStatus.archived => 'Archiver',
      };

  /// Boutons à la largeur de leur texte.
  static const _compact =
      ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(0, 44)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mes formations')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _formateurCode == null ? null : _create,
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle session'),
      ),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    children: [
                      Text(
                          'Créez, ouvrez et clôturez vos sessions. Chaque '
                          'demande est validée une par une.',
                          style: TextStyle(color: AppTheme.muted, height: 1.4)),
                      const SizedBox(height: 14),
                      Text('Toutes les formations',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        for (final item in trainerSections[1].items)
                          OutlinedButton.icon(
                              style: _compact,
                              onPressed: () =>
                                  ShellNav.instance.open(item, section: 1),
                              icon: Icon(item.icon, size: 18),
                              label: Text(item.label)),
                      ]),
                      const SizedBox(height: 18),
                      if (_sessions.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(18),
                                child: Text(
                                    'Aucune session. Créez un brouillon puis ouvrez les inscriptions.'))),
                      for (final session in _sessions) _card(session),
                    ],
                  ))),
    );
  }

  Widget _card(Formation session) {
    final next = _next(session.sessionStatus);
    final center = session.center?.trim() ?? '';
    final dates = period(DateTime.tryParse(session.startsAt ?? ''),
        DateTime.tryParse(session.endsAt ?? ''));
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
          if (center.isNotEmpty || dates != null)
            Text([if (center.isNotEmpty) center, if (dates != null) dates]
                .join(' · ')),
          if (session.nextMeetingAt != null)
            Text('Prochaine séance : ${meetingDate(session.nextMeetingAt!)}'),
          if (session.sessionStatus != TrainingSessionStatus.draft)
            Row(children: [
              Flexible(child: SelectableText('Code : ${session.code}')),
              IconButton(
                tooltip: 'Copier le code',
                icon: const Icon(Icons.copy_outlined, size: 18),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: session.code));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Code copié.')));
                  }
                },
              ),
            ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            Chip(label: Text(session.sessionStatus.label)),
            if (session.listed)
              const Chip(label: Text('Annoncée aux candidats')),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                style: _compact,
                onPressed: () => _review(session),
                icon: const Icon(Icons.how_to_reg_outlined),
                label: const Text('Demandes')),
            if (session.sessionStatus != TrainingSessionStatus.draft) ...[
              _listButton(session, 'participants', Icons.people_alt_outlined,
                  'Participants', ParticipantsScreen(formation: session)),
              _listButton(session, 'paiements', Icons.payments_outlined,
                  'Paiements', PaymentsScreen(formation: session)),
              _listButton(session, 'admis', Icons.emoji_events_outlined,
                  'Admis', AdmisScreen(formation: session)),
            ],
            if (SharingService.instance != null) ...[
              OutlinedButton.icon(
                  style: _compact,
                  onPressed: () => _editDetails(session),
                  icon: const Icon(Icons.edit_calendar_outlined),
                  label: const Text('Informations')),
              OutlinedButton.icon(
                  style: _compact,
                  onPressed: () => _openDocuments(session),
                  icon: const Icon(Icons.folder_open_outlined),
                  label: const Text('Documents')),
            ],
            if (SharingService.instance != null &&
                session.sessionStatus != TrainingSessionStatus.draft)
              OutlinedButton.icon(
                  style: _compact,
                  onPressed: () => _openGroup(session),
                  icon: const Icon(Icons.groups_outlined),
                  label: const Text('Groupe')),
          ]),
          if (next != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
                style: _compact,
                onPressed: () => _transition(session, next),
                icon: const Icon(Icons.arrow_forward),
                label: Text(_action(next))),
          ],
        ]),
      ),
    );
  }
}
