import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

import '../config/public_test.dart';
import '../data/ai_quiz_service.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/source_selection.dart';
import '../models/content.dart';
import '../models/knowledge_entry.dart';
import 'ai_settings_screen.dart';

/// Génération de QCM (brouillons) par IA à partir des textes de la banque.
class AiGenerateScreen extends StatefulWidget {
  final Category? initialCategory;

  const AiGenerateScreen({
    super.key,
    this.initialCategory,
  });

  @override
  State<AiGenerateScreen> createState() => _AiGenerateScreenState();
}

class _AiGenerateScreenState extends State<AiGenerateScreen> {
  final _quiz = QuizRepository();
  final _knowledge = KnowledgeRepository();
  final _settings = SettingsRepository();

  List<Category> _categories = [];
  Category? _category;
  String? _rubrique; // null = toute la banque
  int _count = 5;
  String _concoursType = 'TOUS';
  bool _busy = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final cats = await _quiz.allCategories();

    if (!mounted) return;

    setState(() {
      _categories = cats;
      _category =
          widget.initialCategory ?? (cats.isNotEmpty ? cats.first : null);
      _loading = false;
    });
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  Future<void> _generate() async {
    if (_category == null) return;

    setState(() => _busy = true);

    try {
      final service = await AiQuizService.resolve(_settings);

      if (service == null) {
        _snack(AiQuizService.notReady);
        return;
      }

      final entries = await _knowledge.search(
        rubrique: _rubrique,
      );

      if (entries.isEmpty) {
        _snack('Aucun texte dans la banque pour cette sélection.');
        return;
      }

      // Les textes du thème choisi, et non les premiers de la banque.
      final source = SourceSelection(
        matiere: _rubrique ?? _category!.name,
        instructions: _category!.name,
      ).sources(entries, budget: 12000);

      final generated = await service.generate(
        matiere: _rubrique ?? 'Toutes rubriques',
        sourceText: source,
        count: _count,
      );

      if (generated.isEmpty) {
        _snack('L\'IA n\'a renvoyé aucune question.');
        return;
      }

      final n = await _quiz.insertDrafts(
        _category!.id,
        generated,
        concoursType: _concoursType,
      );

      if (!mounted) return;

      _snack(
        '$n question(s) générée(s) en brouillon. '
        'Relisez puis publiez.',
      );

      Navigator.pop(context, true);
    } catch (e) {
      _snack('Échec de la génération : $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Génération par IA'),
        actions: [
          // La clé et le modèle sont réglés par l'administration.
          if (canSetAi(context.watch<AppState>()))
            IconButton(
              tooltip: 'Réglages IA',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => aiSettingsPage(),
                  ),
                );
              },
            ),
        ],
      ),
      body: PageBody.narrow(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (kPublicTest) ...[
                      Text(AiQuizService.notReady,
                          style: TextStyle(
                              color: AppTheme.warning,
                              fontWeight: FontWeight.w600,
                              height: 1.4)),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      'L\'IA lit les textes de la banque de données et propose des '
                      'QCM. Les questions arrivent en BROUILLON : relis-les et '
                      'corrige-les avant de les publier.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Thème de destination',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<Category>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: _categories
                          .map(
                            (c) => DropdownMenuItem<Category>(
                              value: c,
                              child: Text(c.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() => _category = v);
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Source (rubrique de la banque)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String?>(
                      initialValue: _rubrique,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Toute la banque'),
                        ),
                        for (final r in kRubriques)
                          DropdownMenuItem<String?>(
                            value: r,
                            child: Text(r),
                          ),
                      ],
                      onChanged: (v) {
                        setState(() => _rubrique = v);
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Concours',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _concoursType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'TOUS',
                          child: Text('Les deux (Tous)'),
                        ),
                        DropdownMenuItem(
                          value: 'PRO',
                          child: Text('Professionnel'),
                        ),
                        DropdownMenuItem(
                          value: 'DIRECT',
                          child: Text('Direct'),
                        ),
                      ],
                      onChanged: (v) {
                        setState(
                          () => _concoursType = v ?? 'TOUS',
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Nombre de questions',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(
                          value: 5,
                          label: Text('5'),
                        ),
                        ButtonSegment(
                          value: 10,
                          label: Text('10'),
                        ),
                        ButtonSegment(
                          value: 15,
                          label: Text('15'),
                        ),
                      ],
                      selected: {_count},
                      onSelectionChanged: (selection) {
                        setState(
                          () => _count = selection.first,
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.onFill,
                              ),
                            )
                          : const Icon(Icons.auto_awesome),
                      label: Text(
                        _busy ? 'Génération en cours…' : 'Générer',
                      ),
                      onPressed: _busy || _category == null ? null : _generate,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Astuce : la génération consomme des crédits de ton API et '
                      'nécessite une connexion Internet.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                )),
    );
  }
}
