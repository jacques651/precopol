import 'package:flutter/material.dart';

import '../data/sharing_service.dart';
import '../models/forum_post.dart';
import '../theme/app_theme.dart';
import '../widgets/forum_widgets.dart';
import '../widgets/page_body.dart';

/// Messages signalés. L'administrateur les voit tous, le formateur seulement
/// ceux de ses sessions.
class ForumReportsScreen extends StatefulWidget {
  const ForumReportsScreen({super.key});

  @override
  State<ForumReportsScreen> createState() => _ForumReportsScreenState();
}

class _ForumReportsScreenState extends State<ForumReportsScreen> {
  List<ForumPost> _posts = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final posts = await SharingService.instance!.reportedForumPosts();
      if (!mounted) return;
      setState(() {
        _posts = posts;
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

  Future<void> _keep(ForumPost post) async {
    try {
      await SharingService.instance!.keepForumPost(post.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Messages signalés')),
        body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    children: [
                      if (_error != null)
                        ForumNotice(message: _error!, onRetry: _load)
                      else if (_posts.isEmpty)
                        const ForumNotice(
                            message: 'Aucun message signalé. Tout va bien.'),
                      if (_error == null)
                        for (final post in _posts) _card(post),
                    ],
                  ),
                ),
        ),
      );

  Widget _card(ForumPost post) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                '${post.sessionName ?? 'Forum général'} · '
                '${post.reports} signalement${post.reports > 1 ? 's' : ''}',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.danger)),
            const SizedBox(height: 6),
            ForumByline(post: post),
            const SizedBox(height: 10),
            if (post.title != null)
              Text(post.title!,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            SelectableText(post.body, style: const TextStyle(height: 1.4)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                  onPressed: () => _keep(post),
                  child: const Text('Garder le message')),
              FilledButton(
                  onPressed: () => deleteForumPost(context, post, _load),
                  child: const Text('Supprimer')),
            ]),
          ]),
        ),
      );
}
