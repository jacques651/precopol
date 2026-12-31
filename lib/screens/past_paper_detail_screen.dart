import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../data/repositories/past_paper_repository.dart';
import '../models/past_paper.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_gate.dart';

/// Détail d'un ancien sujet : document joint (Voir/Télécharger) + énoncé/corrigé.
class PastPaperDetailScreen extends StatefulWidget {
  final PastPaper paper;
  const PastPaperDetailScreen({super.key, required this.paper});

  @override
  State<PastPaperDetailScreen> createState() => _PastPaperDetailScreenState();
}

class _PastPaperDetailScreenState extends State<PastPaperDetailScreen> {
  late PastPaper paper = widget.paper;

  Future<void> _reload() async {
    final fresh = await PastPaperRepository().byId(paper.id!);
    if (fresh != null && mounted) setState(() => paper = fresh);
  }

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
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text('Session ${paper.year}')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(paper.title,
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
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
                  Icon(Icons.picture_as_pdf_outlined,
                      size: 18, color: AppTheme.primary),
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
          if (paper.premiumLocked || paper.correction.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            _sectionTitle('Corrigé'),
            const SizedBox(height: 6),
            PremiumGate(
                reserved: paper.isPremium,
                received: !paper.premiumLocked,
                what: 'Ce corrigé',
                onReceived: _reload,
                child: (_) => Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: SelectableText(paper.correction,
                          style: const TextStyle(fontSize: 14, height: 1.5)),
                    )),
          ],
          const SizedBox(height: 20),
        ],
      )),
    );
  }

  Widget _sectionTitle(String t) => Text(t,
      style: TextStyle(
          fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.accent));

  Widget _chip(String t) => Chip(
        label: Text(t, style: const TextStyle(fontSize: 12)),
        visualDensity: VisualDensity.compact,
        backgroundColor: AppTheme.primary.withValues(alpha: 0.06),
        side: BorderSide(color: AppTheme.border),
      );
}
