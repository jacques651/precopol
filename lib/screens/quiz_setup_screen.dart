import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/quiz_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'quiz_admin_screen.dart';
import 'quiz_screen.dart';

/// Module 2 — paramétrage d'une série de QCM (thème + nombre de questions).
class QuizSetupScreen extends StatefulWidget {
  const QuizSetupScreen({super.key});

  @override
  State<QuizSetupScreen> createState() => _QuizSetupScreenState();
}

class _QuizSetupScreenState extends State<QuizSetupScreen> {
  final _repo = QuizRepository();
  List<Category> _categories = [];
  Category? _selected;
  int _count = 10;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cycle = context.read<AppState>().cycle ?? Cycle.officier;
    final cats = await _repo.categoriesForCycle(cycle);
    setState(() {
      _categories = cats;
      _selected = cats.isNotEmpty ? cats.first : null;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Quiz et QCM'),
        actions: [
          IconButton(
            tooltip: 'Gérer les questions',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const QuizAdminScreen()),
              );
              _load();
            },
          ),
        ],
      ),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.card,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Thème',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.muted)),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<Category>(
                            initialValue: _selected,
                            isExpanded: true,
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppTheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            items: _categories
                                .map((c) => DropdownMenuItem(
                                    value: c, child: Text(c.name)))
                                .toList(),
                            onChanged: (c) => setState(() => _selected = c),
                          ),
                          const SizedBox(height: 22),
                          Text('Nombre de questions',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.muted)),
                          const SizedBox(height: 8),
                          Center(
                            child: SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 10, label: Text('10')),
                                ButtonSegment(value: 20, label: Text('20')),
                                ButtonSegment(value: 30, label: Text('30')),
                              ],
                              selected: {_count},
                              onSelectionChanged: (s) =>
                                  setState(() => _count = s.first),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.fill,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Commencer',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16)),
                      onPressed: _selected == null
                          ? null
                          : () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => QuizScreen(
                                    category: _selected!,
                                    count: _count,
                                  ),
                                ),
                              ),
                    ),
                  ],
                )),
    );
  }
}
