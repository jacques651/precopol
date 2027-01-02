import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/premium_gate.dart';
import '../data/repositories/knowledge_repository.dart';
import '../models/knowledge_entry.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Détail d'une entrée : document joint (Voir / Télécharger) + notes.
class KnowledgeEntryDetailScreen extends StatefulWidget {
  final KnowledgeEntry entry;

  /// Présent quand la lecture fait partie d'un programme.
  final VoidCallback? onRead;

  const KnowledgeEntryDetailScreen(
      {super.key, required this.entry, this.onRead});

  @override
  State<KnowledgeEntryDetailScreen> createState() =>
      _KnowledgeEntryDetailScreenState();
}

class _KnowledgeEntryDetailScreenState
    extends State<KnowledgeEntryDetailScreen> {
  late KnowledgeEntry entry = widget.entry;
  VoidCallback? get onRead => widget.onRead;

  /// Relit le cours, que l'abonnement vient peut-être d'ouvrir.
  Future<void> _reload() async {
    for (final found in await KnowledgeRepository().search()) {
      if (found.id == entry.id && mounted) setState(() => entry = found);
    }
  }

  Future<void> _view(BuildContext context) async {
    final path = entry.filePath;
    if (path == null) return;
    final res = await OpenFilex.open(path);
    if (res.type != ResultType.done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ouverture impossible : ${res.message}')),
      );
    }
  }

  Future<void> _download() async {
    final path = entry.filePath;
    if (path == null) return;
    // Ouvre la feuille de partage Android : « Enregistrer dans Fichiers »,
    // Drive, etc. : c'est la façon fiable d'exporter/télécharger le document.
    await Share.shareXFiles([XFile(path)], text: entry.title);
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = (entry.filePath ?? '').isNotEmpty;
    final hasText = entry.content.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text(onRead == null ? 'Fiche' : 'Cours')),
      bottomNavigationBar: onRead == null || entry.closed
          ? null
          : PageActionBar(
              child: FilledButton(
                  onPressed: onRead, child: const Text('J\'ai terminé'))),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(entry.title,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(entry.rubrique,
                style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.accent,
                    fontWeight: FontWeight.w700)),
          ),
          if (entry.closed) ...[
            const SizedBox(height: 16),
            PremiumGate(
              reserved: true,
              received: false,
              what: 'Ce cours',
              onReceived: _reload,
              child: (_) => const SizedBox.shrink(),
            ),
          ],
          if (hasFile) ...[
            const SizedBox(height: 16),
            if (entry.fileName != null)
              Row(
                children: [
                  Icon(Icons.picture_as_pdf_outlined,
                      size: 18, color: AppTheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(entry.fileName!,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Voir'),
                    onPressed: () => _view(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Télécharger'),
                    onPressed: _download,
                  ),
                ),
              ],
            ),
          ],
          if (hasText) ...[
            const SizedBox(height: 18),
            Text('Notes',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accent)),
            const SizedBox(height: 6),
            SelectableText(entry.content,
                style: const TextStyle(fontSize: 15, height: 1.5)),
          ],
          if ((entry.sourceRef ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(Icons.gavel, size: 16, color: AppTheme.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Source : ${entry.sourceRef}',
                      style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.accent)),
                ),
              ],
            ),
          ],
          if (!hasFile && !hasText && !entry.closed) ...[
            const SizedBox(height: 24),
            Center(
              child: Text('Aucun document ni note pour cette fiche.',
                  style: TextStyle(color: AppTheme.muted)),
            ),
          ],
        ],
      )),
    );
  }
}
