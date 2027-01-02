import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import 'flashcards_screen.dart';
import 'knowledge_entry_detail_screen.dart';

/// Cours et fiches Premium du candidat. Sans abonnement, les titres se lisent
/// et chaque page explique comment l'ouvrir.
class PremiumContentsScreen extends StatefulWidget {
  const PremiumContentsScreen({super.key});

  @override
  State<PremiumContentsScreen> createState() => _PremiumContentsScreenState();
}

typedef _Row = ({
  String title,
  String detail,
  IconData icon,
  bool closed,
  WidgetBuilder builder
});

class _PremiumContentsScreenState extends State<PremiumContentsScreen> {
  List<_Row>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cycle = context.read<AppState>().cycle ?? Cycle.officier;
    try {
      final rows = <_Row>[
        for (final entry in await KnowledgeRepository().search())
          if (entry.isPremium)
            (
              title: entry.title,
              detail: 'Cours',
              icon: Icons.menu_book_outlined,
              closed: entry.closed,
              builder: (_) => KnowledgeEntryDetailScreen(entry: entry),
            ),
        for (final card in await QuizRepository().flashcardsForCycle(cycle))
          if (card.isPremium)
            (
              title: card.title,
              detail: 'Fiche de révision',
              icon: Icons.style_outlined,
              closed: card.closed,
              builder: (_) => FlashcardsScreen(only: card.id),
            ),
      ];
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _failed = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('premium_contents', error, stackTrace);
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('Cours et fiches Premium')),
      body: PageBody.narrow(
        child: rows == null
            ? _failed
                ? Center(child: LoadError(onRetry: _load))
                : const Center(child: CircularProgressIndicator())
            : rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                        'L\'administrateur n\'a pas encore ajouté de cours ni '
                        'de fiche Premium.',
                        style: TextStyle(color: AppTheme.muted)),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: rows.length,
                    itemBuilder: (context, i) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: IconTile(rows[i].icon),
                        title: Text(rows[i].title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(rows[i].detail),
                        trailing: Icon(
                            rows[i].closed
                                ? Icons.lock_outline
                                : Icons.chevron_right,
                            color: AppTheme.muted),
                        onTap: () async {
                          await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: rows[i].builder));
                          if (mounted) await _load();
                        },
                      ),
                    ),
                  ),
      ),
    );
  }
}
