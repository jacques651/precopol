import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../models/past_paper.dart';
import '../theme/app_theme.dart';

/// Détail d'un ancien sujet : document joint (Voir/Télécharger) + énoncé/corrigé.
class PastPaperDetailScreen extends StatelessWidget {
  final PastPaper paper;
  const PastPaperDetailScreen({super.key, required this.paper});

  Future<void> _view(BuildContext context) async {
    if (paper.filePath == null) return;
    final res = await OpenFilex.open(paper.filePath!);
    if (res.type != ResultType.done && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ouverture impossible : ${res.message}')),
      );
    }
  }

  Future<void> _download() async {
    if (paper.filePath == null) return;
    await Share.shareXFiles([XFile(paper.filePath!)], text: paper.title);
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = (paper.filePath ?? '').isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F7),
      appBar: AppBar(title: Text('Session ${paper.year}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(paper.title,
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              _chip(paper.subject ?? 'Épreuve'),
              _chip(paper.cycleRestrict == 'OFFICIER'
                  ? 'Officier'
                  : (paper.cycleRestrict == 'COMMISSAIRE'
                      ? 'Commissaire'
                      : 'Tous cycles')),
            ],
          ),
          if (hasFile) ...[
            const SizedBox(height: 16),
            if (paper.fileName != null)
              Row(
                children: [
                  const Icon(Icons.picture_as_pdf_outlined,
                      size: 18, color: AppTheme.navy),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(paper.fileName!,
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
          if (paper.statement.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            _sectionTitle('Énoncé'),
            const SizedBox(height: 6),
            SelectableText(paper.statement,
                style: const TextStyle(fontSize: 14, height: 1.5)),
          ],
          if (paper.correction.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            _sectionTitle('Corrigé'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.navy.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AppTheme.navy.withValues(alpha: 0.12)),
              ),
              child: SelectableText(paper.correction,
                  style: const TextStyle(fontSize: 14, height: 1.5)),
            ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Text(t,
      style: const TextStyle(
          fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.accent));

  Widget _chip(String t) => Chip(
        label: Text(t, style: const TextStyle(fontSize: 12)),
        visualDensity: VisualDensity.compact,
        backgroundColor: AppTheme.navy.withValues(alpha: 0.06),
        side: BorderSide(color: AppTheme.navy.withValues(alpha: 0.15)),
      );
}
