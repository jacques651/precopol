import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/forum_post.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/forum_widgets.dart';
import '../widgets/page_body.dart';
import 'thread_screen.dart';

/// Forum général : les sujets, du plus récent au plus ancien.
class ForumScreen extends StatelessWidget {
  const ForumScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final id = SharingService.authorId(context.watch<AppState>());
    return id == null
        ? Scaffold(
            appBar: AppBar(title: const Text('Forum général')),
            backgroundColor: AppTheme.surface,
            body: const PageBody.narrow(child: ForumGate(child: SizedBox())),
          )
        : _Topics(key: ValueKey(id));
  }
}

class _Topics extends StatefulWidget {
  const _Topics({super.key});

  @override
  State<_Topics> createState() => _TopicsState();
}

class _TopicsState extends State<_Topics> {
  List<ForumPost> _topics = const [];
  bool _loading = true;
  bool _more = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool older = false}) async {
    try {
      final page = await SharingService.instance!
          .forumTopics(before: older ? _topics.last.createdAt : null);
      if (!mounted) return;
      setState(() {
        _topics = older ? [..._topics, ...page] : page;
        _more = page.length == AccountService.forumPageSize;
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

  Future<void> _create() async {
    final published = await showDialog<bool>(
        context: context, builder: (_) => const _NewTopicDialog());
    if (published == true) await _load();
  }

  Future<void> _open(ForumPost topic) async {
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => ThreadScreen(topic: topic)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Forum général')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _create,
          icon: const Icon(Icons.add),
          label: const Text('Nouveau sujet'),
        ),
        body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    children: [
                      if (kPublicTest)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                          child: Text(
                              'Version de test : vos messages restent sur cet '
                              'appareil. Les autres testeurs ne les voient pas.',
                              style: TextStyle(
                                  color: AppTheme.muted, height: 1.4)),
                        ),
                      if (_error != null)
                        ForumNotice(message: _error!, onRetry: _load)
                      else if (_topics.isEmpty)
                        const ForumNotice(
                            message: 'Aucun sujet pour le moment. Posez la '
                                'première question !'),
                      for (final topic in _topics) _card(topic),
                      if (_more && _error == null)
                        TextButton(
                            onPressed: () => _load(older: true),
                            child: const Text('Voir les sujets plus anciens')),
                    ],
                  ),
                ),
        ),
      );

  Widget _card(ForumPost topic) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          title: Text(topic.title!,
              style:
                  TextStyle(fontWeight: FontWeight.w700, color: AppTheme.ink)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(topic.body, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              ForumByline(post: topic),
            ],
          ),
          trailing: Icon(Icons.chevron_right, color: AppTheme.muted),
          onTap: () => _open(topic),
        ),
      );
}

class _NewTopicDialog extends StatefulWidget {
  const _NewTopicDialog();

  @override
  State<_NewTopicDialog> createState() => _NewTopicDialogState();
}

class _NewTopicDialogState extends State<_NewTopicDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = 'Écrivez un titre et un message.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await SharingService.instance!
          .createForumPost(title: _title.text, body: _body.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // La fenêtre reste ouverte : le texte n'est pas perdu.
      if (mounted) {
        setState(() {
          _error = '$error';
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Nouveau sujet'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _title,
              maxLength: 160,
              decoration: const InputDecoration(
                  labelText: 'Titre', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _body,
              minLines: 3,
              maxLines: 8,
              maxLength: 4000,
              decoration: const InputDecoration(
                  labelText: 'Message',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
            ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: AppTheme.danger)),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: _sending ? null : () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: _sending ? null : _publish,
              child: Text(_sending ? 'Envoi...' : 'Publier')),
        ],
      );
}
