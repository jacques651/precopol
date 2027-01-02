import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/content_sync.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';

/// Envoi aux candidats des contenus modifiés par l'administrateur.
///
/// L'envoi est volontaire : une erreur de saisie ou une suppression ne part
/// jamais sans confirmation.
class ContentPublishCard extends StatefulWidget {
  const ContentPublishCard({super.key, this.compact = false});

  /// Une seule ligne, ou un bouton s'il reste des contenus à envoyer.
  final bool compact;

  @override
  State<ContentPublishCard> createState() => _ContentPublishCardState();
}

class _ContentPublishCardState extends State<ContentPublishCard> {
  ContentChanges? _changes;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Recompte au retour d'une page de gestion.
    ShellNav.instance.addListener(_count);
    _count();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_count);
    super.dispose();
  }

  Future<void> _count() async {
    final changes = await ContentSync.instance.pendingChanges();
    if (mounted) setState(() => _changes = changes);
  }

  Future<void> _publish(ContentChanges changes) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Envoyer aux candidats'),
        content: Text('${_summary(changes)}.\n\nTous les candidats recevront '
            'ces changements à leur prochaine connexion à Internet.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    var message = 'Contenus envoyés aux candidats.';
    try {
      await ContentSync.instance.publish();
    } on AccountException catch (error) {
      message = error.message;
    }
    await _count();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static String _summary(ContentChanges changes) {
    String part(int count, String one, String many) =>
        '$count ${count > 1 ? many : one}';
    return [
      if (changes.added > 0) part(changes.added, 'ajout', 'ajouts'),
      if (changes.modified > 0)
        part(changes.modified, 'modification', 'modifications'),
      if (changes.removed > 0) part(changes.removed, 'retrait', 'retraits'),
    ].join(' · ');
  }

  Widget _line(ContentChanges? changes, bool pending) {
    if (changes == null) return const SizedBox.shrink();
    if (pending) {
      return FilledButton.icon(
        onPressed: _busy ? null : () => _publish(changes),
        style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
        icon: const Icon(Icons.cloud_upload_outlined, size: 18),
        label: Text(_busy
            ? 'Envoi en cours…'
            : 'Envoyer aux candidats · ${changes.total}'),
      );
    }
    final held = changes.heldBack;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(held > 0 ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
            size: 18, color: AppTheme.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
              held > 0
                  ? '$held contenu${held > 1 ? 's' : ''} à compléter avant '
                      'l\'envoi'
                  : 'Les candidats ont vos derniers contenus',
              style: TextStyle(
                  fontSize: 12.5, letterSpacing: 0, color: AppTheme.muted)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final changes = _changes;
    final pending = changes != null && changes.total > 0;
    if (widget.compact) return _line(changes, pending);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                    pending
                        ? Icons.cloud_upload_outlined
                        : Icons.cloud_done_outlined,
                    color: AppTheme.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Contenus partagés',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        changes == null
                            ? 'Vérification…'
                            : pending
                                ? 'À envoyer : ${_summary(changes)}'
                                : 'Les candidats ont vos derniers contenus.',
                        style: TextStyle(fontSize: 13, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (changes != null && changes.heldBack > 0) ...[
              const SizedBox(height: 8),
              Text(
                changes.heldBack > 1
                    ? '${changes.heldBack} contenus restent sur cet appareil : '
                        'fichier joint sans texte, ou texte trop long.'
                    : '1 contenu reste sur cet appareil : fichier joint sans '
                        'texte, ou texte trop long.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
              ),
            ],
            if (pending) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : () => _publish(changes),
                icon: const Icon(Icons.send_outlined, size: 18),
                label:
                    Text(_busy ? 'Envoi en cours…' : 'Envoyer aux candidats'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
