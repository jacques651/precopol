import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/candidate_training_repository.dart';
import '../data/repositories/formation_repository.dart';
import '../data/training_sync.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/forum_widgets.dart';
import '../widgets/page_body.dart';
import 'group_chat_screen.dart';

typedef _Room = ({Formation session, bool leads, bool canWrite});

/// Forums des sessions suivies ou encadrées. Aucun code à saisir : valider une
/// inscription ouvre le forum.
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<_Room> _rooms = const [];
  bool _loading = true;
  String? _loadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Le compte peut être ouvert depuis cet écran.
    final id = context.watch<AppState>().account?.id;
    if (id == _loadedFor) return;
    _loadedFor = id;
    _load();
  }

  Future<void> _load({bool force = false}) async {
    await _read();
    if (await TrainingSync.instance.pull(force: force) && mounted) {
      await _read();
    }
  }

  Future<void> _read() async {
    final me = context.read<AppState>().account;
    var rooms = <_Room>[];
    try {
      if (me != null) {
        rooms = [
          for (final session
              in await FormationRepository().allForFormateur(me.id))
            if (session.sessionStatus != TrainingSessionStatus.draft)
              (session: session, leads: true, canWrite: true),
          for (final item
              in await CandidateTrainingRepository().allForParticipant(me.id))
            if (item.enrollment.isApproved &&
                item.enrollment.accessStatus != TrainingAccessStatus.locked)
              (
                session: item.formation,
                leads: false,
                canWrite: item.enrollment.canUsePrivateSpace
              ),
        ];
      }
    } catch (error, stackTrace) {
      logRecoverableError('groups_screen', error, stackTrace);
    }
    if (!mounted) return;
    setState(() {
      _rooms = rooms;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Groupes de discussion')),
        body: PageBody.narrow(
          child: ForumGate(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () => _load(force: true),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(12),
                      children: [
                        if (_rooms.isEmpty)
                          const ForumNotice(
                              message: 'Le forum d\'une session s\'ouvre dès '
                                  'que l\'inscription est validée.'),
                        for (final room in _rooms) _card(room),
                      ],
                    ),
                  ),
          ),
        ),
      );

  Widget _card(_Room room) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          leading: Icon(Icons.groups_outlined, color: AppTheme.primary),
          title: Text(room.session.name,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(room.canWrite
              ? room.session.sessionStatus.label
              : 'Lecture seule'),
          trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => GroupChatScreen(
                        sessionId: room.session.id,
                        sessionName: room.session.name,
                        leads: room.leads,
                        canWrite: room.canWrite,
                      ))),
        ),
      );
}
