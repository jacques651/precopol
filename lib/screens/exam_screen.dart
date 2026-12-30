import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/exam_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../models/exam.dart';
import '../state/app_state.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'exam_result_screen.dart';

/// Module 3 — simulateur d'examen blanc (deux épreuves + note éliminatoire).
///
/// Version MVP : chaque épreuve tire un échantillon de questions. Le score est
/// ramené sur 20, puis la règle réglementaire (< 07/20) est appliquée par la
/// logique métier d'[ExamSession].
class ExamScreen extends StatefulWidget {
  const ExamScreen({super.key});

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> with ExerciseInProgress {
  static const int _questionsPerSubject = 5;

  final _quiz = QuizRepository();
  final _examRepo = ExamRepository();

  bool _loading = true;
  List<Subject> _subjects = [];
  // Questions à plat, avec le sujet associé.
  final List<_ExamItem> _items = [];
  int _index = 0;
  int? _selected;
  final Map<int, int> _correctBySubject = {}; // subjectId -> nb bonnes réponses

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final cycle = state.cycle ?? Cycle.officier;
    final concoursType = state.concoursType?.code ?? 'TOUS';
    final subjects = await _quiz.allSubjects();
    final items = <_ExamItem>[];
    final availableSubjects = <Subject>[];
    final correctBySubject = <int, int>{};

    for (final s in subjects) {
      final qs = await _quiz.questionsForSubject(
        s.id,
        limit: _questionsPerSubject,
        cycle: cycle,
        concoursType: concoursType,
      );

      if (qs.isEmpty) {
        continue;
      }

      availableSubjects.add(s);

      for (final q in qs) {
        items.add(_ExamItem(subject: s, question: q));
      }
      correctBySubject[s.id] = 0;
    }

    setState(() {
      _items
        ..clear()
        ..addAll(items);
      _subjects = availableSubjects;
      _correctBySubject
        ..clear()
        ..addAll(correctBySubject);
      _loading = false;
    });
  }

  _ExamItem get _current => _items[_index];

  Future<void> _next() async {
    if (_selected == _current.question.correctIndex) {
      final sid = _current.subject.id;
      _correctBySubject[sid] = (_correctBySubject[sid] ?? 0) + 1;
    }
    if (_index + 1 < _items.length) {
      setState(() {
        _index++;
        _selected = null;
      });
    } else {
      await _finish();
    }
  }

  Future<void> _finish() async {
    final userId = context.read<AppState>().user!.id;
    final cycle = context.read<AppState>().cycle!;
    final sessionId = _examRepo.newId();

    final results = <ExamResult>[];
    for (final s in _subjects) {
      final total = _items.where((i) => i.subject.id == s.id).length;
      final correct = _correctBySubject[s.id] ?? 0;
      final scoreOn20 = total == 0 ? 0.0 : correct / total * 20.0;
      results.add(ExamResult(
        id: _examRepo.newId(),
        sessionId: sessionId,
        subjectId: s.id,
        subjectTitle: s.title,
        score: double.parse(scoreOn20.toStringAsFixed(2)),
        coefficient: s.coefficient,
      ));
    }

    final session = ExamSession(
      id: sessionId,
      userId: userId,
      cycle: cycle.code,
      startedAt: DateTime.now(),
      finishedAt: DateTime.now(),
      results: results,
    );
    await _examRepo.saveSession(session);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => ExamResultScreen(session: session)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
          body: PageBody.narrow(
              child: Center(child: CircularProgressIndicator())));
    }
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Concours blanc')),
        body: const Center(child: Text('Banque de questions insuffisante.')),
      );
    }

    final item = _current;
    return Scaffold(
      appBar: AppBar(
        title: Text('Concours blanc · ${_index + 1}/${_items.length}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / _items.length,
            backgroundColor: AppTheme.onFillFaint,
          ),
        ),
      ),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${item.subject.title} · coef ${item.subject.coefficient}',
              style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 14),
          Text(item.question.text,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          ...List.generate(item.question.options.length, (i) {
            final selected = i == _selected;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _selected = i),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppTheme.accent.withValues(alpha: 0.10)
                        : null,
                    border: Border.all(
                        color:
                            selected ? AppTheme.accent : AppTheme.fieldBorder,
                        width: 1.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(item.question.options[i].text,
                      style: const TextStyle(fontSize: 15)),
                ),
              ),
            );
          }),
        ],
      )),
      bottomNavigationBar: PageActionBar(
        child: FilledButton(
          onPressed: _selected == null ? null : _next,
          child: Text(_index + 1 < _items.length ? 'Suivant' : 'Terminer'),
        ),
      ),
    );
  }
}

class _ExamItem {
  final Subject subject;
  final Question question;
  const _ExamItem({required this.subject, required this.question});
}
