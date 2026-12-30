import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../data/forum_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Détail d'un sujet du forum : message initial + réponses.
class ThreadScreen extends StatefulWidget {
  final Map<String, dynamic> post;
  final ForumService service;
  final Map<String, String> cfg;
  const ThreadScreen(
      {super.key,
      required this.post,
      required this.service,
      required this.cfg});

  @override
  State<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends State<ThreadScreen> {
  final _reply = TextEditingController();
  List<Map<String, dynamic>> _replies = [];
  bool _loading = true;
  bool _sending = false;

  String get _postId => '${widget.post['id']}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.service.replies(_postId);
      setState(() {
        _replies = r;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erreur : $e')));
      }
    }
  }

  Future<void> _send() async {
    final body = _reply.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final name = (widget.cfg['name'] ?? '').isNotEmpty
          ? widget.cfg['name']!
          : (context.read<AppState>().user?.name ?? 'Candidat');

      await widget.service.addReply(
        threadId: _postId,
        author: name,
        body: body,
      );
      _reply.clear();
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

  String _when(Object? v) {
    final d = (v as String?) ?? '';
    return d.length >= 16 ? d.substring(0, 16).replaceAll('T', ' ') : d;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Sujet')),
      body: PageBody.narrow(
          child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('${p['title']}',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary)),
                const SizedBox(height: 6),
                Text('${p['author'] ?? 'Candidat'} · ${_when(p['created_at'])}',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                const SizedBox(height: 12),
                Text('${p['body']}', style: const TextStyle(height: 1.4)),
                const Divider(height: 28),
                Text('Réponses (${_replies.length})',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: AppTheme.accent)),
                const SizedBox(height: 8),
                if (_loading)
                  const Center(child: CircularProgressIndicator())
                else if (_replies.isEmpty)
                  Text('Aucune réponse pour l\'instant.',
                      style: TextStyle(color: AppTheme.muted))
                else
                  ..._replies.map((r) => Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${r['body']}',
                                style: const TextStyle(height: 1.4)),
                            const SizedBox(height: 6),
                            Text(
                                '${r['author'] ?? 'Candidat'} · ${_when(r['created_at'])}',
                                style: TextStyle(
                                    fontSize: 11, color: AppTheme.muted)),
                          ],
                        ),
                      )),
              ],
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
                      controller: _reply,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Répondre…',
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
}
