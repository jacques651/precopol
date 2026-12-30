import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/mock_exam_repository.dart';
import '../models/enums.dart';
import '../models/mock_exam.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'compose_exam_screen.dart';
import 'generate_subject_screen.dart';
import 'saved_subjects_screen.dart';
import 'mock_exam_admin_screen.dart';

/// Concours blanc : liste des épreuves complètes à composer.
class ConcoursBlancScreen extends StatefulWidget {
  const ConcoursBlancScreen({super.key});

  @override
  State<ConcoursBlancScreen> createState() => _ConcoursBlancScreenState();
}

class _ConcoursBlancScreenState extends State<ConcoursBlancScreen> {
  final _repo = MockExamRepository();
  List<MockExam> _exams = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final st = context.read<AppState>();
    final cycle = st.cycle ?? Cycle.officier;
    final e =
        await _repo.forCycle(cycle, concoursType: st.concoursType?.code ?? 'TOUS');
    setState(() {
      _exams = e;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bySubject = <String, List<MockExam>>{};
    for (final e in _exams) {
      bySubject.putIfAbsent(e.subject ?? 'Épreuve', () => []).add(e);
    }
    final subjects = bySubject.keys.toList()..sort();

    return Scaffold(
      backgroundColor: const Color(0xFFF2F5F7),
      appBar: AppBar(
        title: const Text('Concours blanc'),
        actions: [
          IconButton(
            tooltip: 'Mes sujets générés',
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SavedSubjectsScreen())),
          ),
          IconButton(
            tooltip: 'Gérer les épreuves',
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onPressed: () async {
              final cycle = context.read<AppState>().cycle ?? Cycle.officier;
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => MockExamAdminScreen(initialCycle: cycle)),
              );
              _load();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.navy,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Générer un sujet inédit (IA)'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const GenerateSubjectScreen())),
            ),
          ),
          Expanded(
            child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _exams.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.assignment_outlined,
                            size: 56, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          'Aucune épreuve disponible.\n'
                          'Génère-en par IA (inspirées des annales) ou importe-en '
                          'via l\'administration (icône en haut).',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final sub in subjects) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 6),
                        child: Text(sub,
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.navy)),
                      ),
                      for (final e in bySubject[sub]!) _card(e),
                    ],
                  ],
                ),
          ),
        ],
      ),
    );
  }

  Widget _card(MockExam e) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ComposeExamScreen(exam: e)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.assignment_outlined,
                  color: AppTheme.navy, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.title,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 3),
                    Text('Durée : ${e.durationMins} min',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600)),
                  ],
                ),
              ),
              const Icon(Icons.play_arrow, color: AppTheme.accent),
            ],
          ),
        ),
      ),
    );
  }
}
