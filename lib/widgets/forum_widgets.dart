import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/sharing_service.dart';
import '../models/enums.dart';
import '../models/forum_post.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'account_needed.dart';

/// N'affiche le forum qu'à un compte connecté : chacun écrit sous son nom.
class ForumGate extends StatelessWidget {
  const ForumGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (SharingService.authorId(state) != null) return child;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: state.hasServer
          ? const AccountNeeded(
              message: 'Pour lire le forum et y écrire, il faut un compte. '
                  'Vos résultats actuels y seront rattachés.')
          : Text(
              'Le forum relie les candidats par Internet. Il s\'ouvrira dès '
              'que le serveur de l\'application sera en service.',
              style: TextStyle(color: AppTheme.muted, height: 1.45)),
    );
  }
}

/// Message centré, avec un bouton pour réessayer après une coupure.
class ForumNotice extends StatelessWidget {
  const ForumNotice({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(children: [
          Icon(Icons.forum_outlined, size: 48, color: AppTheme.muted),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, height: 1.45)),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onRetry, child: const Text('Réessayer')),
          ],
        ]),
      );
}

/// Auteur, qualité et date d'un message.
class ForumByline extends StatelessWidget {
  const ForumByline({super.key, required this.post});

  final ForumPost post;

  @override
  Widget build(BuildContext context) => Text(
        [
          post.authorName,
          if (post.authorRole == UserRole.formateur) 'Formateur',
          if (post.authorRole == UserRole.admin) 'Administrateur',
          post.when,
        ].join(' · '),
        style: TextStyle(fontSize: 12, color: AppTheme.muted),
      );
}

/// Menu « Signaler » ou « Supprimer » d'un message.
class ForumPostMenu extends StatelessWidget {
  const ForumPostMenu({
    super.key,
    required this.post,
    required this.onDeleted,
    this.moderator = false,
  });

  final ForumPost post;

  /// Le formateur dans le forum de sa session. L'administrateur l'est partout.
  final bool moderator;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final mine = post.authorId == SharingService.authorId(state);
    final admin =
        state.account?.role == UserRole.admin || (kPublicTest && state.isAdmin);
    return PopupMenuButton<String>(
      tooltip: 'Options du message',
      icon: Icon(Icons.more_vert, size: 18, color: AppTheme.muted),
      onSelected: (value) => value == 'delete'
          ? deleteForumPost(context, post, onDeleted)
          : _report(context),
      itemBuilder: (_) => [
        if (!mine)
          const PopupMenuItem(value: 'report', child: Text('Signaler')),
        if (mine || moderator || admin)
          const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
      ],
    );
  }

  Future<void> _report(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await _confirm(context,
        title: 'Signaler ce message',
        body: 'Un modérateur le relira. Son auteur ne saura pas qui l\'a '
            'signalé.',
        action: 'Signaler');
    if (!confirmed) return;
    try {
      await SharingService.instance!.reportForumPost(post.id);
      messenger.showSnackBar(const SnackBar(
          content: Text('Message signalé. Merci, un modérateur le relira.')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('$error')));
    }
  }
}

/// Demande confirmation, supprime, puis prévient l'écran.
Future<void> deleteForumPost(
    BuildContext context, ForumPost post, VoidCallback onDeleted) async {
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await _confirm(context,
      title: 'Supprimer ce message',
      body: post.title == null
          ? 'Le message disparaîtra pour tout le monde.'
          : 'Le sujet et toutes ses réponses disparaîtront pour tout le monde.',
      action: 'Supprimer');
  if (!confirmed) return;
  try {
    await SharingService.instance!.deleteForumPost(post.id);
    onDeleted();
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('$error')));
  }
}

Future<bool> _confirm(BuildContext context,
        {required String title,
        required String body,
        required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Champ d'écriture en bas d'une discussion.
class ForumComposer extends StatefulWidget {
  const ForumComposer({super.key, required this.hint, required this.onSend});

  final String hint;

  /// Le texte reste dans le champ si l'envoi échoue.
  final Future<void> Function(String body) onSend;

  @override
  State<ForumComposer> createState() => _ForumComposerState();
}

class _ForumComposerState extends State<ForumComposer> {
  final _input = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(body);
      _input.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  counterText: '',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24)),
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.small(
              heroTag: null,
              tooltip: 'Envoyer',
              onPressed: _sending ? null : _send,
              child: const Icon(Icons.send),
            ),
          ]),
        ),
      );
}
