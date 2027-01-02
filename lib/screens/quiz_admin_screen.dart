import 'package:flutter/material.dart';

import '../config/features.dart';
import '../data/repositories/quiz_repository.dart';
import '../models/content.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'ai_generate_screen.dart';

const _difficultyLabels = {1: 'Facile', 2: 'Moyen', 3: 'Difficile'};

/// Administration des QCM : ajout/édition/suppression de questions par thème.
class QuizAdminScreen extends StatefulWidget {
  const QuizAdminScreen({super.key});

  @override
  State<QuizAdminScreen> createState() => _QuizAdminScreenState();
}

class _QuizAdminScreenState extends State<QuizAdminScreen> {
  final _repo = QuizRepository();
  List<Category> _categories = [];
  Category? _category;
  List<Question> _questions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final cats = await _repo.allCategories();
    setState(() {
      _categories = cats;
      _category = cats.isNotEmpty ? cats.first : null;
    });
    await _loadQuestions();
  }

  Future<void> _loadQuestions() async {
    if (_category == null) {
      setState(() {
        _questions = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    final qs = await _repo.adminQuestionsForCategory(_category!.id);
    setState(() {
      _questions = qs;
      _loading = false;
    });
  }

  Future<void> _openForm({Question? question}) async {
    if (_category == null) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => QuizQuestionFormScreen(
          categories: _categories,
          category: _category!,
          question: question,
        ),
      ),
    );
    if (saved == true) _loadQuestions();
  }

  Future<void> _confirmDelete(Question q) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: const Text('Supprimer cette question ?'),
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
    if (ok == true) {
      await _repo.deleteQuestion(q.id);
      _loadQuestions();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Gérer les QCM'),
        actions: [
          if (kAiReady)
            IconButton(
              tooltip: 'Générer par IA',
              icon: const Icon(Icons.auto_awesome),
              onPressed: _category == null
                  ? null
                  : () async {
                      final done = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                AiGenerateScreen(initialCategory: _category)),
                      );
                      if (done == true) _loadQuestions();
                    },
            ),
          IconButton(
            tooltip: 'Publier tous les brouillons',
            icon: const Icon(Icons.publish_outlined),
            onPressed: _category == null
                ? null
                : () async {
                    await _repo.publishAllDrafts(_category!.id);
                    _loadQuestions();
                  },
          ),
        ],
      ),
      floatingActionButton: _category == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter'),
            ),
      body: PageBody(
          child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: AppTheme.primary.withValues(alpha: 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Thème',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                DropdownButtonFormField<Category>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.folder_open),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.card,
                  ),
                  items: _categories
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _category = v);
                    _loadQuestions();
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _questions.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Aucune question dans ce thème.\n'
                            'Appuyez sur « Ajouter ».',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.muted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _questions.length,
                        itemBuilder: (_, i) => _card(_questions[i], i + 1),
                      ),
          ),
        ],
      )),
    );
  }

  Widget _card(Question q, int index) {
    final correct = q.options.firstWhere((o) => o.isCorrect,
        orElse: () => const AnswerOption(
            id: 0, questionId: 0, text: '(aucune)', isCorrect: false));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('$index. ${q.text}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14)),
                ),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _openForm(question: q)),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline, color: AppTheme.danger),
                    onPressed: () => _confirmDelete(q)),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.check_circle, size: 15, color: AppTheme.success),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(correct.text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppTheme.success)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(_difficultyLabels[q.difficulty] ?? '·',
                      style: TextStyle(fontSize: 11, color: AppTheme.primary)),
                ),
              ],
            ),
            if (q.isDraft)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text('Brouillon (IA)',
                          style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.warning,
                              fontWeight: FontWeight.w600)),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        await _repo.publishQuestion(q.id);
                        _loadQuestions();
                      },
                      icon: const Icon(Icons.publish_outlined, size: 18),
                      label: const Text('Publier'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Formulaire d'ajout / édition d'une question QCM.
class QuizQuestionFormScreen extends StatefulWidget {
  final List<Category> categories;
  final Category category;
  final Question? question;
  const QuizQuestionFormScreen({
    super.key,
    required this.categories,
    required this.category,
    this.question,
  });

  @override
  State<QuizQuestionFormScreen> createState() => _QuizQuestionFormScreenState();
}

class _QuizQuestionFormScreenState extends State<QuizQuestionFormScreen> {
  final _repo = QuizRepository();
  final _formKey = GlobalKey<FormState>();
  late Category _category;
  late final TextEditingController _text;
  late final TextEditingController _explanation;
  int _difficulty = 1;
  String _concoursType = 'TOUS';
  final List<TextEditingController> _options = [];
  int _correctIndex = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final q = widget.question;
    _category = widget.category;
    _text = TextEditingController(text: q?.text ?? '');
    _explanation = TextEditingController(text: q?.explanation ?? '');
    _difficulty = q?.difficulty ?? 1;
    _concoursType = q?.concoursType ?? 'TOUS';
    if (q != null && q.options.isNotEmpty) {
      for (final o in q.options) {
        _options.add(TextEditingController(text: o.text));
      }
      _correctIndex = q.options.indexWhere((o) => o.isCorrect);
      if (_correctIndex < 0) _correctIndex = 0;
    } else {
      _options.addAll([TextEditingController(), TextEditingController()]);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _explanation.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    if (_options.length >= 6) return;
    setState(() => _options.add(TextEditingController()));
  }

  void _removeOption(int i) {
    if (_options.length <= 2) return;
    setState(() {
      _options[i].dispose();
      _options.removeAt(i);
      if (_correctIndex >= _options.length) _correctIndex = _options.length - 1;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final opts = _options.map((c) => c.text.trim()).toList();
    if (opts.any((t) => t.isEmpty)) {
      _snack('Chaque option doit être remplie.');
      return;
    }
    setState(() => _saving = true);
    final optionMaps = <Map<String, Object?>>[
      for (var i = 0; i < opts.length; i++)
        {'text': opts[i], 'correct': i == _correctIndex}
    ];
    await _repo.saveQuestion(
      id: widget.question?.id,
      categoryId: _category.id,
      text: _text.text.trim(),
      explanation: _explanation.text.trim(),
      difficulty: _difficulty,
      options: optionMaps,
      concoursType: _concoursType,
    );
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.question != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(isEdit ? 'Modifier la question' : 'Nouvelle question')),
      body: PageBody(
          child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<Category>(
              initialValue: _category,
              decoration: const InputDecoration(
                  labelText: 'Thème', border: OutlineInputBorder()),
              items: widget.categories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.name)))
                  .toList(),
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _text,
              decoration: const InputDecoration(
                  labelText: 'Question',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 2,
              maxLines: 5,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Question requise' : null,
            ),
            const SizedBox(height: 14),
            const Text('Difficulté',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Facile')),
                ButtonSegment(value: 2, label: Text('Moyen')),
                ButtonSegment(value: 3, label: Text('Difficile')),
              ],
              selected: {_difficulty},
              onSelectionChanged: (s) => setState(() => _difficulty = s.first),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _concoursType,
              decoration: const InputDecoration(
                  labelText: 'Concours', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'TOUS', child: Text('Les deux (Tous)')),
                DropdownMenuItem(value: 'PRO', child: Text('Professionnel')),
                DropdownMenuItem(value: 'DIRECT', child: Text('Direct')),
              ],
              onChanged: (v) => setState(() => _concoursType = v ?? 'TOUS'),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Réponses (cochez la bonne)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                TextButton.icon(
                  onPressed: _options.length >= 6 ? null : _addOption,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Option'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...List.generate(_options.length, (i) => _optionRow(i)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _explanation,
              decoration: const InputDecoration(
                  labelText: 'Correction / article de loi (facultatif)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 2,
              maxLines: 6,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppTheme.onFill))
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      )),
    );
  }

  Widget _optionRow(int i) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Marquer comme bonne réponse',
            onPressed: () => setState(() => _correctIndex = i),
            icon: Icon(
              _correctIndex == i
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
              color: _correctIndex == i ? AppTheme.accent : AppTheme.muted,
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: _options[i],
              decoration: InputDecoration(
                hintText: 'Option ${i + 1}',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: _options.length <= 2 ? null : () => _removeOption(i),
          ),
        ],
      ),
    );
  }
}
