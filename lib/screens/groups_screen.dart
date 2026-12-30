import '../utils/app_logger.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/forum_service.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'forum_settings_screen.dart';
import 'group_chat_screen.dart';

/// Forum : liste des groupes de discussion de l'utilisateur.
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _settings = SettingsRepository();
  ForumService? _service;
  Map<String, String> _cfg = const {};
  List<Map<String, dynamic>> _groups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final cfg = await _settings.forumConfig();
    _cfg = cfg;
    if ((cfg['url'] ?? '').isEmpty || (cfg['key'] ?? '').isEmpty) {
      setState(() {
        _service = null;
        _loading = false;
      });
      return;
    }
    _service = ForumService(cfg['url']!, cfg['key']!);
    _groups = await _settings.myGroups();
    setState(() => _loading = false);
  }

  Future<void> _openSettings() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const ForumSettingsScreen()));
    _init();
  }

  String _genCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _addLocalGroup(Map<String, dynamic> g) async {
    final id = (g['id'] as num).toInt();
    if (!_groups.any((e) => (e['id'] as num).toInt() == id)) {
      _groups.insert(0, {
        'id': id,
        'name': g['name'],
        'invite_code': g['invite_code'],
      });
      await _settings.saveGroups(_groups);
      setState(() {});
    }
  }

  Future<void> _createGroup() async {
    final nameC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Créer un groupe'),
        content: TextField(
          controller: nameC,
          decoration: const InputDecoration(
              labelText: 'Nom du groupe', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Créer')),
        ],
      ),
    );
    if (ok != true || nameC.text.trim().isEmpty) return;
    try {
      final g = await _service!.createGroup(
        name: nameC.text.trim(),
        code: _genCode(),
        creator: _cfg['name'] ?? 'Candidat',
      );
      await _addLocalGroup(g);
      await _register((g['id'] as num).toInt());
      _open(g);
    } catch (e) {
      _snack('Échec : $e');
    }
  }

  Future<void> _joinGroup() async {
    final codeC = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Rejoindre un groupe'),
        content: TextField(
          controller: codeC,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
              labelText: 'Code d\'invitation', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Rejoindre')),
        ],
      ),
    );
    if (ok != true || codeC.text.trim().isEmpty) return;
    try {
      final g = await _service!.findByCode(codeC.text.trim().toUpperCase());
      if (g == null) {
        _snack('Aucun groupe avec ce code.');
        return;
      }
      await _addLocalGroup(g);
      await _register((g['id'] as num).toInt());
      _open(g);
    } catch (e) {
      _snack('Échec : $e');
    }
  }

  Future<void> _register(int groupId) async {
    try {
      final cycle = context.read<AppState>().cycle ?? Cycle.officier;
      await _service!.joinMember(
        groupId: groupId,
        name: (_cfg['name'] ?? '').isNotEmpty ? _cfg['name']! : 'Candidat',
        cycle: cycle.code,
      );
    } catch (error, stackTrace) {
      logRecoverableError('groups_screen', error, stackTrace);
    }
  }

  Future<void> _open(Map<String, dynamic> g) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GroupChatScreen(
          groupId: (g['id'] as num).toInt(),
          groupName: '${g['name']}',
          inviteCode: '${g['invite_code']}',
          service: _service!,
          cfg: _cfg,
        ),
      ),
    );
    _groups = await _settings.myGroups();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Forums de session'),
        actions: [
          IconButton(
            tooltip: 'Réglages',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      floatingActionButton: _service == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'join',
                  onPressed: _joinGroup,
                  backgroundColor: AppTheme.fill,
                  icon: const Icon(Icons.login),
                  label: const Text('Rejoindre'),
                ),
                const SizedBox(height: 10),
                FloatingActionButton.extended(
                  heroTag: 'create',
                  onPressed: _createGroup,
                  icon: const Icon(Icons.group_add),
                  label: const Text('Créer'),
                ),
              ],
            ),
      body: PageBody.narrow(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_service == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_outlined, size: 56, color: AppTheme.muted),
              const SizedBox(height: 12),
              Text('Forum non configuré. Renseigne l\'URL et la clé Supabase.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.settings_outlined),
                label: const Text('Configurer'),
                onPressed: _openSettings,
              ),
            ],
          ),
        ),
      );
    }
    if (_groups.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Aucun groupe. Crée un groupe et invite tes collègues, '
            'ou rejoins-en un avec un code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.muted),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _groups.length,
      itemBuilder: (_, i) {
        final g = _groups[i];
        return Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppTheme.fill,
              child: Icon(Icons.groups, color: AppTheme.onFill),
            ),
            title: Text('${g['name']}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Code : ${g['invite_code']}',
                style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(g),
          ),
        );
      },
    );
  }
}
