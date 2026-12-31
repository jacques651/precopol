import 'package:flutter/material.dart';

import '../data/sharing_service.dart';
import '../models/forum_post.dart';
import '../theme/app_theme.dart';
import '../widgets/forum_widgets.dart';
import '../widgets/page_body.dart';

/// Un sujet du forum général et ses réponses.
class ThreadScreen extends StatefulWidget {
  const ThreadScreen({super.key, required this.topic});

  final ForumPost topic;

  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  List<ForumPost> _replies = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final replies =
          await SharingService.instance!.forumReplies(widget.topic.id);
      if (!mounted) return;
      setState(() {
        _replies = replies;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<void> _send(String body) async {
    await SharingService.instance!
        .createForumPost(parentId: widget.topic.id, body: body);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final topic = widget.topic;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Sujet'), actions: [
        ForumPostMenu(post: topic, onDeleted: () => Navigator.pop(context)),
      ]),
      body: PageBody.narrow(
        child: Column(children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Text(topic.title!,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary)),
                  const SizedBox(height: 6),
                  ForumByline(post: topic),
                  const SizedBox(height: 12),
                  SelectableText(topic.body,
                      style: const TextStyle(height: 1.4)),
                  const Divider(height: 28),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else if (_error != null)
                    ForumNotice(message: _error!, onRetry: _load)
                  else ...[
                    Text(
                        _replies.isEmpty
                            ? 'Aucune réponse pour l\'instant.'
                            : 'Réponses (${_replies.length})',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.muted)),
                    const SizedBox(height: 8),
                    for (final reply in _replies) _reply(reply),
                  ],
                ],
              ),
            ),
          ),
          ForumComposer(hint: 'Répondre...', onSend: _send),
        ]),
      ),
    );
  }

  Widget _reply(ForumPost reply) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: ForumByline(post: reply)),
              ForumPostMenu(post: reply, onDeleted: _load),
            ]),
            SelectableText(reply.body, style: const TextStyle(height: 1.4)),
          ]),
        ),
      );
}
