import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'premium_screen.dart';
import '../widgets/premium_gate.dart';
import '../data/repositories/quiz_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../models/library.dart';
import '../widgets/trainer_contents_card.dart';

/// Fiches de révision (offline).
class FlashcardsScreen extends StatefulWidget {
  const FlashcardsScreen({super.key, this.only, this.onRead});

  /// Limite l'écran à la fiche du programme ou d'un thème.
  final int? only;
  final VoidCallback? onRead;

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen> {
  final _repo = QuizRepository();
  List<Flashcard> _cards = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cycle = context.read<AppState>().cycle ?? Cycle.officier;
    final cards = await _repo.flashcardsForCycle(cycle);
    if (!mounted) return;
    setState(() {
      _cards = widget.only == null
          ? cards
          : cards.where((card) => card.id == widget.only).toList();
      _loading = false;
    });
  }

  /// Une ligne par fiche fermée : la liste reste lisible.
  Widget _closed() => TextButton.icon(
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
        onPressed: () async {
          await Navigator.push(context,
              MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
          if (mounted) await _load();
        },
        icon: const Icon(Icons.lock_outline, size: 18),
        label: const Text('Réservée au Premium · voir les offres'),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
          title: Text(widget.onRead == null
              ? 'Fiches de révision'
              : 'Fiche de révision')),
      bottomNavigationBar: widget.onRead == null
          ? null
          : PageActionBar(
              child: FilledButton(
                  onPressed: widget.onRead,
                  child: const Text('J\'ai terminé'))),
      body: PageBody.narrow(
          child: TrainerContentsCard.above(LibrarySpace.cards,
              shown: widget.onRead == null && widget.only == null,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _cards.isEmpty
                      ? const Center(child: Text('Aucune fiche disponible.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _cards.length,
                          itemBuilder: (_, i) {
                            final c = _cards[i];
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Expanded(
                                        child: Text(c.title,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16)),
                                      ),
                                      if (c.isPremium) const PremiumBadge(),
                                    ]),
                                    const SizedBox(height: 8),
                                    if (c.closed)
                                      _closed()
                                    else
                                      Text(c.content,
                                          style: const TextStyle(height: 1.4)),
                                    if (c.articleRef != null) ...[
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Icon(Icons.gavel,
                                              size: 15, color: AppTheme.accent),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(c.articleRef!,
                                                style: TextStyle(
                                                    fontSize: 12,
                                                    color: AppTheme.accent,
                                                    fontStyle:
                                                        FontStyle.italic)),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ))),
    );
  }
}
