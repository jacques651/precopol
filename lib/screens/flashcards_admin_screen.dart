import 'package:flutter/material.dart';

import '../data/repositories/quiz_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Administration des fiches de révision. Comme les autres contenus, les
/// changements partent chez les candidats avec « Publier ».
class FlashcardsAdminScreen extends StatefulWidget {
  const FlashcardsAdminScreen({super.key});

  @override
  State<FlashcardsAdminScreen> createState() => _FlashcardsAdminScreenState();
}

class _FlashcardsAdminScreenState extends State<FlashcardsAdminScreen> {
  final _repo = QuizRepository();
  List<Category> _categories = const [];
  List<Flashcard> _cards = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final categories = await _repo.allCategories();
    final cards = await _repo.adminFlashcards();
    if (!mounted) return;
    setState(() {
      _categories = categories;
      _cards = cards;
      _loading = false;
    });
  }

  Future<void> _edit([Flashcard? card]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                FlashcardFormScreen(categories: _categories, card: card)));
    if (saved == true) await _load();
  }

  Future<void> _delete(Flashcard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la fiche ?'),
        content: Text(card.title),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    await _repo.deleteFlashcard(card.id);
    await _load();
  }

  String _details(Flashcard card) => [
        for (final category in _categories)
          if (category.id == card.categoryId) category.name,
        _audience(card.cycleRestrict),
        if (card.isPremium) 'Premium',
      ].join(' · ');

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Fiches de révision')),
        floatingActionButton: _categories.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: _edit,
                icon: const Icon(Icons.add),
                label: const Text('Ajouter')),
        body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _cards.isEmpty
                  ? Center(
                      child: Text('Aucune fiche.',
                          style: TextStyle(color: AppTheme.muted)))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                      children: [
                        for (final card in _cards)
                          Card(
                            child: ListTile(
                              title: Text(card.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text(_details(card)),
                              onTap: () => _edit(card),
                              trailing: IconButton(
                                  tooltip: 'Supprimer',
                                  icon: Icon(Icons.delete_outline,
                                      color: AppTheme.danger),
                                  onPressed: () => _delete(card)),
                            ),
                          ),
                      ],
                    ),
        ),
      );
}

String _audience(String code) {
  for (final cycle in Cycle.values) {
    if (cycle.code == code) return cycle.label;
  }
  return 'Tous les concours';
}

class FlashcardFormScreen extends StatefulWidget {
  const FlashcardFormScreen({super.key, required this.categories, this.card});

  final List<Category> categories;
  final Flashcard? card;

  @override
  State<FlashcardFormScreen> createState() => _FlashcardFormScreenState();
}

class _FlashcardFormScreenState extends State<FlashcardFormScreen> {
  late final _title = TextEditingController(text: widget.card?.title);
  late final _content = TextEditingController(text: widget.card?.content);
  late final _article = TextEditingController(text: widget.card?.articleRef);
  late int _category = widget.card?.categoryId ?? widget.categories.first.id;
  late String _cycle = widget.card?.cycleRestrict ?? 'TOUS';
  late bool _premium = widget.card?.isPremium ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final field in [_title, _content, _article]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _content.text.trim().isEmpty) {
      setState(() => _error = 'Écrivez un titre et un texte.');
      return;
    }
    setState(() => _saving = true);
    final article = _article.text.trim();
    await QuizRepository().saveFlashcard(
      id: widget.card?.id,
      categoryId: _category,
      cycleRestrict: _cycle,
      title: _title.text,
      content: _content.text,
      articleRef: article.isEmpty ? null : article,
      isPremium: _premium,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(
            title: Text(
                widget.card == null ? 'Nouvelle fiche' : 'Modifier la fiche')),
        body: PageBody(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Titre')),
              const SizedBox(height: 14),
              TextField(
                  controller: _content,
                  minLines: 6,
                  maxLines: 16,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Texte', alignLabelWithHint: true)),
              const SizedBox(height: 14),
              TextField(
                  controller: _article,
                  decoration: const InputDecoration(
                      labelText: 'Article de loi (facultatif)')),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Thème'),
                items: [
                  for (final category in widget.categories)
                    DropdownMenuItem(
                        value: category.id, child: Text(category.name)),
                ],
                onChanged: (value) => _category = value ?? _category,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _cycle,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Concours'),
                items: [
                  for (final code in [
                    'TOUS',
                    for (final cycle in Cycle.values) cycle.code
                  ])
                    DropdownMenuItem(value: code, child: Text(_audience(code))),
                ],
                onChanged: (value) => _cycle = value ?? _cycle,
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Réservée au Premium'),
                value: _premium,
                onChanged: (value) => setState(() => _premium = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: AppTheme.danger)),
              ],
              const SizedBox(height: 14),
              FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Enregistrer')),
            ],
          ),
        ),
      );
}
