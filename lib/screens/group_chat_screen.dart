import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../ai/resilient_ai_service.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/sharing_service.dart';
import '../models/forum_post.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/forum_widgets.dart';
import '../widgets/page_body.dart';

/// Discussion entre le formateur et les membres validés d'une session.
class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({
    super.key,
    required this.sessionId,
    required this.sessionName,
    required this.leads,
    required this.canWrite,
  });

  final String sessionId;
  final String sessionName;

  /// Le formateur de la session en modère les messages.
  final bool leads;
  final bool canWrite;

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen>
    with WidgetsBindingObserver {
  static const _refreshEvery = Duration(seconds: 10);

  /// Du plus récent au plus ancien : la liste s'affiche à l'envers.
  List<ForumPost> _messages = const [];
  Timer? _timer;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_refreshEvery, (_) => _load());
  }

  /// Rien n'est demandé au serveur pendant que l'application est cachée.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      _startTimer();
    } else {
      _timer?.cancel();
    }
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final messages =
          await SharingService.instance!.sessionMessages(widget.sessionId);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    } finally {
      _busy = false;
    }
  }

  Future<void> _send(String body) async {
    await SharingService.instance!
        .createForumPost(sessionId: widget.sessionId, body: body);
    if (mounted) await _load();
  }

  /// Interroge l'assistant, limité aux textes de la banque, puis propose de
  /// publier sa réponse sous le nom de la personne qui l'a demandée.
  Future<void> _askAssistant() async {
    final question = await showDialog<String>(
        context: context, builder: (_) => const _QuestionDialog());
    if (question == null || question.isEmpty || !mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    var answer = 'Aucun texte de la banque de données ne permet de répondre à '
        'cette question.';
    var found = false;
    String? notice;
    try {
      final rag = await KnowledgeRepository().ragContext(question);
      if (rag.context.trim().isNotEmpty) {
        final ai = await ResilientAiService(settings: SettingsRepository()).ask(
            question: question, context: rag.context, sources: rag.sources);
        answer = [
          ai.text,
          if (rag.sources.isNotEmpty) 'Sources : ${rag.sources.join(' · ')}',
        ].join('\n\n');
        notice = ai.notice;
        found = true;
      }
    } catch (error) {
      answer = 'L\'assistant n\'a pas pu répondre. Réessayez plus tard.';
    }
    if (!mounted) return;
    Navigator.of(context).pop();

    final publish = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Réponse de l\'assistant'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
              child: SelectableText(
                  [if (notice != null) notice, answer].join('\n\n'))),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Fermer')),
          if (found && widget.canWrite)
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Publier dans le forum')),
        ],
      ),
    );
    if (publish != true) return;
    final body =
        'Question : $question\n\nRéponse de l\'assistant IA :\n$answer';
    try {
      await _send(body.length > 4000 ? '${body.substring(0, 3990)}...' : body);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: Text(widget.sessionName), actions: [
          if (kAiReady)
            IconButton(
              tooltip: 'Demander à l\'assistant',
              icon: const Icon(Icons.smart_toy_outlined),
              onPressed: _askAssistant,
            ),
        ]),
        body: PageBody.narrow(
          child: Column(children: [
            // Une coupure ne cache pas les messages déjà reçus.
            if (_error != null && _messages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_error!, style: TextStyle(color: AppTheme.danger)),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                      ? SingleChildScrollView(
                          child: ForumNotice(
                              message: _error ??
                                  'Aucun message. Lancez la discussion !',
                              onRetry: _error == null ? null : _load))
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.all(12),
                          itemCount: _messages.length,
                          itemBuilder: (_, i) => _bubble(_messages[i]),
                        ),
            ),
            if (widget.canWrite)
              ForumComposer(hint: 'Message...', onSend: _send)
            else
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Session terminée : lecture seule.',
                      style: TextStyle(color: AppTheme.muted)),
                ),
              ),
          ]),
        ),
      );

  Widget _bubble(ForumPost post) {
    final mine =
        post.authorId == SharingService.authorId(context.read<AppState>());
    return Align(
      key: ValueKey(post.id),
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: .86,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
          decoration: BoxDecoration(
            color: mine ? AppTheme.surfaceAlt : AppTheme.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.border),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: ForumByline(post: post)),
              ForumPostMenu(
                  post: post, moderator: widget.leads, onDeleted: _load),
            ]),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SelectableText(post.body,
                  style: TextStyle(color: AppTheme.ink, height: 1.4)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _QuestionDialog extends StatefulWidget {
  const _QuestionDialog();

  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  final _question = TextEditingController();

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Demander à l\'assistant'),
        content: TextField(
          controller: _question,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
              hintText: 'Votre question juridique...',
              border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _question.text.trim()),
              child: const Text('Demander')),
        ],
      );
}
