import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/progress_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../data/repositories/study_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../state/app_state.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'quiz_result_screen.dart';

/// Module 2 — déroulé d'une série de QCM avec correction instantanée sourcée.
class QuizScreen extends StatefulWidget {
  final Category category;
  final int count;
  const QuizScreen({super.key, required this.category, required this.count});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> with ExerciseInProgress {
  final _quiz = QuizRepository();
  final _progress = ProgressRepository();

  List<Question> _questions = [];
  int _index = 0;
  int? _selected;
  bool _validated = false;
  int _correct = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final type = context.read<AppState>().concoursType?.code ?? 'TOUS';
    final qs = await _quiz.questionsForCategory(widget.category.id,
        limit: widget.count, concoursType: type);
    setState(() {
      _questions = qs;
      _loading = false;
    });
  }

  Question get _current => _questions[_index];

  void _validate() {
    if (_selected == null) return;
    setState(() {
      _validated = true;
      if (_selected == _current.correctIndex) _correct++;
    });
  }

  Future<void> _next() async {
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _selected = null;
        _validated = false;
      });
    } else {
      final userId = context.read<AppState>().user!.id;
      await _progress.recordBatch(
        userId: userId,
        categoryId: widget.category.id,
        answered: _questions.length,
        correct: _correct,
      );
      await StudyRepository().record(
        userId,
        StudyLog.quiz(widget.category.id),
        result: StudyResult(
          title: widget.category.name,
          correct: _correct,
          total: _questions.length,
          date: DateTime.now().toIso8601String(),
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => QuizResultScreen(
            total: _questions.length,
            correct: _correct,
            categoryName: widget.category.name,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
          body: PageBody.narrow(
              child: Center(child: CircularProgressIndicator())));
    }
    if (_questions.isEmpty) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: Text(widget.category.name)),
        body: const Center(
            child: Text('Aucune question disponible pour ce thème.')),
      );
    }

    final q = _current;
    return Scaffold(
      appBar: AppBar(
        title: Text('${_index + 1} / ${_questions.length}'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_index + 1) / _questions.length,
            backgroundColor: AppTheme.onFillFaint,
          ),
        ),
      ),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.category.name,
              style: TextStyle(color: AppTheme.muted, fontSize: 13)),
          const SizedBox(height: 8),
          Text(q.text,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          ...List.generate(q.options.length, (i) => _optionTile(q, i)),
          if (_validated) _explanation(q),
        ],
      )),
      bottomNavigationBar: PageActionBar(
        child: _validated
            ? FilledButton(
                onPressed: _next,
                child: Text(_index + 1 < _questions.length
                    ? 'Question suivante'
                    : 'Voir le résultat'),
              )
            : FilledButton(
                onPressed: _selected == null ? null : _validate,
                child: const Text('Valider'),
              ),
      ),
    );
  }

  Widget _optionTile(Question q, int i) {
    final isCorrect = i == q.correctIndex;
    final isSelected = i == _selected;
    Color? bg;
    Color border = AppTheme.fieldBorder;
    IconData? trailing;
    if (_validated) {
      if (isCorrect) {
        bg = AppTheme.success.withValues(alpha: 0.10);
        border = AppTheme.success;
        trailing = Icons.check_circle;
      } else if (isSelected) {
        bg = AppTheme.danger.withValues(alpha: 0.10);
        border = AppTheme.danger;
        trailing = Icons.cancel;
      }
    } else if (isSelected) {
      bg = AppTheme.accent.withValues(alpha: 0.10);
      border = AppTheme.accent;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _validated ? null : () => setState(() => _selected = i),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border, width: 1.4),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(
                  child: Text(q.options[i].text,
                      style: const TextStyle(fontSize: 15))),
              if (trailing != null) Icon(trailing, color: border),
            ],
          ),
        ),
      ),
    );
  }

  Widget _explanation(Question q) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: AppTheme.primary),
              const SizedBox(width: 6),
              Text('Correction',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppTheme.primary)),
            ],
          ),
          const SizedBox(height: 6),
          Text(q.explanation,
              style: const TextStyle(fontSize: 14, height: 1.4)),
        ],
      ),
    );
  }
}
