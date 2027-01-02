import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/repositories/past_paper_repository.dart';
import '../models/enums.dart';
import '../models/past_paper.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_gate.dart';
import 'past_paper_detail_screen.dart';
import '../models/library.dart';
import '../widgets/trainer_contents_card.dart';

/// Module Anciens sujets — liste des annales par année.
class PastPapersScreen extends StatefulWidget {
  const PastPapersScreen({super.key});

  @override
  State<PastPapersScreen> createState() => _PastPapersScreenState();
}

class _PastPapersScreenState extends State<PastPapersScreen> {
  final _repo = PastPaperRepository();
  final _searchCtrl = TextEditingController();
  String _query = '';
  List<PastPaper> _papers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final st = context.read<AppState>();
    final cycle = st.cycle ?? Cycle.officier;
    final papers = await _repo.forCycle(cycle,
        concoursType: st.concoursType?.code ?? 'TOUS');
    setState(() {
      _papers = papers;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<PastPaper> get _filtered {
    if (_query.trim().isEmpty) return _papers;
    final q = _query.toLowerCase();
    return _papers
        .where((p) =>
            p.title.toLowerCase().contains(q) ||
            (p.subject ?? '').toLowerCase().contains(q) ||
            p.statement.toLowerCase().contains(q) ||
            ((kPublicTest || !p.isPremium) &&
                p.correction.toLowerCase().contains(q)))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    // Regroupe par année (décroissante).
    final byYear = <int, List<PastPaper>>{};
    for (final p in _filtered) {
      byYear.putIfAbsent(p.year, () => []).add(p);
    }
    final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Annales et corrigés'),
      ),
      body: PageBody(
          child: TrainerContentsCard.above(LibrarySpace.papers,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _papers.isEmpty
                      ? const Center(
                          child: Text('Aucun sujet disponible pour ce cycle.'))
                      : Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                              child: TextField(
                                controller: _searchCtrl,
                                decoration: InputDecoration(
                                  hintText: 'Rechercher dans les sujets…',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: _query.isEmpty
                                      ? null
                                      : IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _query = '');
                                          }),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  isDense: true,
                                ),
                                onChanged: (v) => setState(() => _query = v),
                              ),
                            ),
                            Expanded(
                              child: _filtered.isEmpty
                                  ? const Center(child: Text('Aucun résultat.'))
                                  : ListView(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 4, 16, 16),
                                      children: [
                                        for (final y in years) ...[
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                top: 8, bottom: 6),
                                            child: Text('Session $y',
                                                style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w800,
                                                    color: AppTheme.primary)),
                                          ),
                                          for (final p in byYear[y]!) _card(p),
                                        ],
                                      ],
                                    ),
                            ),
                          ],
                        ))),
    );
  }

  Widget _card(PastPaper p) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PastPaperDetailScreen(paper: p)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.description_outlined,
                  color: AppTheme.accent, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.subject ?? p.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 3),
                    Text(p.statement,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                  ],
                ),
              ),
              if (p.isPremium) const PremiumBadge(),
              Icon(Icons.chevron_right, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }
}
