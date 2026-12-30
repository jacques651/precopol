import 'dart:async';
import '../utils/app_logger.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../ai/resilient_ai_service.dart';
import '../data/forum_service.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Discussion de groupe (type WhatsApp).
class GroupChatScreen extends StatefulWidget {
  final int groupId;
  final String groupName;
  final String inviteCode;
  final ForumService service;
  final Map<String, String> cfg;
  const GroupChatScreen({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.inviteCode,
    required this.service,
    required this.cfg,
  });

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  Timer? _poll;
  bool _sending = false;
  bool _firstLoad = true;

  String get _myName => (widget.cfg['name'] ?? '').isNotEmpty
      ? widget.cfg['name']!
      : (context.read<AppState>().user?.name ?? 'Candidat');

  @override
  void initState() {
    super.initState();
    _registerMembership();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  Future<void> _registerMembership() async {
    try {
      final cycle = context.read<AppState>().cycle ?? Cycle.officier;
      await widget.service.joinMember(
        groupId: widget.groupId,
        name: _myName,
        cycle: cycle.code,
      );
    } catch (error, stackTrace) {
      logRecoverableError('group_chat_screen', error, stackTrace);
      // table absente ou hors-ligne : on ignore
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await widget.service.messages(widget.groupId);
      final grew = m.length != _messages.length;
      if (mounted) setState(() => _messages = m);
      if (grew) _scrollToEnd();
    } catch (error, stackTrace) {
      logRecoverableError('group_chat_screen', error, stackTrace);
      // silencieux : on réessaie au prochain tick
    } finally {
      _firstLoad = false;
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final cycle = context.read<AppState>().cycle ?? Cycle.officier;
      await widget.service.sendMessage(
        groupId: widget.groupId,
        author: _myName,
        cycle: cycle.code,
        body: body,
      );
      _input.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Échec : $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Interroger l'assistant IA (strictement sourcé sur la banque) pour
  /// départager la discussion, puis publier éventuellement la réponse.
  Future<void> _askAssistant() async {
    final qC = TextEditingController();
    final ask = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Demander à l\'assistant'),
        content: TextField(
          controller: qC,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Ta question juridique…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Demander')),
        ],
      ),
    );
    if (ask != true || qC.text.trim().isEmpty || !mounted) return;
    final q = qC.text.trim();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    String answer;
    try {
      final rag = await KnowledgeRepository().ragContext(q);
      if (rag.context.trim().isEmpty) {
        answer =
            'Aucun texte de la banque de données ne fonde de réponse à cette question.';
      } else {
        // Assistant offline-first : IA distante si joignable, sinon banque
        // locale (même couche que l'onglet Assistant).
        final ai = await ResilientAiService(
          settings: SettingsRepository(),
        ).ask(question: q, context: rag.context, sources: rag.sources);
        answer = ai.text;
        if (rag.sources.isNotEmpty) {
          answer += '\n\nSources : ${rag.sources.join(' · ')}';
        }
      }
    } catch (e) {
      answer = 'Erreur : $e';
    }
    if (!mounted) return;
    Navigator.of(context).pop(); // ferme le loader

    final publish = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Réponse de l\'assistant'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: SelectableText(answer)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Fermer')),
          FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Publier au groupe')),
        ],
      ),
    );
    if (publish == true) {
      try {
        await widget.service.sendMessage(
          groupId: widget.groupId,
          author: '🤖 Assistant IA',
          cycle: '',
          body: 'Q : $q\n\n$answer',
        );
        await _load();
      } catch (e) {
        _snack('Publication impossible : $e');
      }
    }
  }

  void _invite() {
    Share.share(
      'Rejoins mon groupe « ${widget.groupName} » sur PRECO-PN.\n'
      'Code d\'invitation : ${widget.inviteCode}',
    );
  }

  Future<void> _showMembers() async {
    List<Map<String, dynamic>> members;
    try {
      members = await widget.service.members(widget.groupId);
    } catch (e) {
      _snack('Erreur : $e');
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(8),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Membres (${members.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            if (members.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Aucun membre enregistré.'),
              ),
            ...members.map((m) => ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppTheme.fill,
                    child: Icon(Icons.person, color: AppTheme.onFill),
                  ),
                  title: Text('${m['member_name']}'),
                  subtitle: Text('${m['cycle'] ?? ''}'),
                )),
          ],
        ),
      ),
    );
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Quitter le groupe'),
        content: Text('Quitter « ${widget.groupName} » ? '
            'Tu ne verras plus ses messages (tu pourras le rejoindre à nouveau '
            'avec le code).'),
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
    if (ok != true) return;
    try {
      await widget.service.leaveMember(groupId: widget.groupId, name: _myName);
    } catch (error, stackTrace) {
      logRecoverableError('group_chat_screen', error, stackTrace);
    }
    await SettingsRepository().removeGroup(widget.groupId);
    if (mounted) Navigator.pop(context);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String _time(Object? v) {
    final d = (v as String?) ?? '';
    return d.length >= 16 ? d.substring(11, 16) : '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.groupName, style: const TextStyle(fontSize: 17)),
            Text('Code : ${widget.inviteCode}',
                style:
                    const TextStyle(fontSize: 11, color: AppTheme.onFillMuted)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Demander à l\'assistant',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: _askAssistant,
          ),
          IconButton(
            tooltip: 'Inviter',
            icon: const Icon(Icons.person_add_alt),
            onPressed: _invite,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'members') _showMembers();
              if (v == 'leave') _leave();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'members', child: Text('Membres')),
              PopupMenuItem(value: 'leave', child: Text('Quitter le groupe')),
            ],
          ),
        ],
      ),
      body: PageBody.narrow(
          child: Column(
        children: [
          Expanded(
            child: _firstLoad
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Text('Aucun message. Lance la discussion !',
                            style: TextStyle(color: AppTheme.muted)))
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(12),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) => _bubble(_messages[i]),
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Message…',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24)),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FloatingActionButton.small(
                    onPressed: _sending ? null : _send,
                    child: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      )),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final mine = '${m['author']}' == _myName;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: mine ? AppTheme.fill : AppTheme.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text('${m['author'] ?? 'Candidat'}',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary)),
            Text('${m['body']}',
                style: TextStyle(color: mine ? AppTheme.onFill : AppTheme.ink)),
            const SizedBox(height: 2),
            Text(_time(m['created_at']),
                style:
                    const TextStyle(fontSize: 10, color: AppTheme.onFillMuted)),
          ],
        ),
      ),
    );
  }
}
