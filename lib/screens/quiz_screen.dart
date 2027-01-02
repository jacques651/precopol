import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/progress_sync.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/quiz_repository.dart';
import '../data/repositories/study_repository.dart';
import '../models/content.dart';
import '../models/enums.dart';
import '../models/study.dart';
import '../state/app_state.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/page_body.dart';
import 'quiz_result_screen.dart';

/// Déroulé d'une série de QCM avec correction instantanée sourcée.
class QuizScreen extends StatefulWidget {
  const QuizScreen(
      {super.key, required Category this.category, this.count = 10})
      : mistakes = false,
        isTest = false,
        questions = null,
        heading = null;

  /// Questions d'un formateur. Elles ne comptent pas dans les thèmes communs.
  const QuizScreen.given(
      {super.key,
      required List<Question> this.questions,
      required String this.heading})
      : category = null,
        count = 0,
        mistakes = false,
        isTest = false;

  /// Questions mélangées de tous les thèmes.
  const QuizScreen.mixed({super.key, this.count = 10})
      : category = null,
        mistakes = false,
        isTest = false,
        questions = null,
        heading = null;

  /// Questions manquées et pas encore réussies.
  const QuizScreen.mistakes({super.key, this.count = 20})
      : category = null,
        mistakes = true,
        isTest = false,
        questions = null,
        heading = null;

  /// Test qui valide un thème.
  const QuizScreen.test({super.key, required Category this.category})
      : count = kTestQuestions,
        mistakes = false,
        isTest = true,
        questions = null,
        heading = null;

  /// Absent quand la série réunit plusieurs thèmes.
  final Category? category;
  final int count;
  final bool mistakes;
  final bool isTest;
  final List<Question>? questions;
  final String? heading;

  String get title => heading != null
      ? heading!
      : mistakes
          ? 'Revoir mes erreurs'
          : category == null
              ? 'Quiz rapide'
              : isTest
                  ? 'Test · ${category!.name}'
                  : category!.name;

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
  final Map<int, bool> _answers = {};
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  int get _correct => _answers.values.where((good) => good).length;

  @override
  void initState() {
    super.initState();
    if (widget.questions case final given?) {
      _questions = given;
      _loading = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final type = state.concoursType?.code ?? 'TOUS';
    final category = widget.category;
    try {
      final questions = category != null
          ? await _quiz.questionsForCategory(category.id,
              limit: widget.count, concoursType: type)
          : await _quiz.questionsForCycle(
              state.cycle ?? Cycle.officier,
              limit: widget.count,
              concoursType: type,
              ids: widget.mistakes
                  ? (await StudyRepository().load(state.user!.id)).mistakes
                  : null,
            );
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _loading = false;
      });
    } catch (error, stackTrace) {
      logRecoverableError('quiz_screen', error, stackTrace);
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Question get _current => _questions[_index];

  void _validate() {
    if (_selected == null) return;
    setState(() {
      _validated = true;
      _answers[_current.id] = _selected == _current.correctIndex;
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
      await _finish();
    }
  }

  Future<void> _finish() async {
    if (_saving) return;
    _saving = true;
    if (widget.questions != null) return _showResult();
    final userId = context.read<AppState>().user!.id;
    final category = widget.category;
    final total = _questions.length;
    final passed = _correct / total * 100 >= kTestPassRate;
    try {
      // Une série mélangée compte pour chacun de ses thèmes.
      for (final id in {for (final q in _questions) q.categoryId}) {
        final asked = _questions.where((q) => q.categoryId == id);
        await _progress.recordBatch(
          userId: userId,
          categoryId: id,
          answered: asked.length,
          correct: asked.where((q) => _answers[q.id] ?? false).length,
        );
      }
      await StudyRepository().record(
        userId,
        category != null
            ? StudyLog.quiz(category.id)
            : widget.mistakes
                ? StudyLog.review
                : StudyLog.mixedQuiz,
        also: [if (widget.isTest && passed) StudyLog.test(category!.id)],
        answers: _answers,
        result: StudyResult(
          title: widget.title,
          correct: _correct,
          total: total,
          date: DateTime.now().toIso8601String(),
        ),
      );
    } catch (error, stackTrace) {
      // Le candidat voit au moins son résultat.
      logRecoverableError('quiz_screen', error, stackTrace);
    }
    unawaited(ProgressSync.instance.sync(force: true));
    if (!mounted) return;
    _showResult(widget.isTest ? passed : null);
  }

  void _showResult([bool? validated]) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => QuizResultScreen(
          total: _questions.length,
          correct: _correct,
          categoryName: widget.title,
          themeValidated: validated,
          again: widget.questions == null
              ? null
              : (_) => QuizScreen.given(
                  questions: [...widget.questions!]..shuffle(),
                  heading: widget.title),
        ),
      ),
    );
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
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
            child: Text(_failed
                ? 'Les questions n\'ont pas pu être chargées.'
                : widget.mistakes
                    ? 'Aucune erreur à revoir.'
                    : 'Aucune question disponible.')),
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
          Text(widget.title,
              style: TextStyle(color: AppTheme.muted, fontSize: 13)),
          const SizedBox(height: 8),
          Text(q.text,
              style:
                  const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          ...List.generate(q.options.length, (i) => _optionTile(q, i)),
          if (_validated && q.explanation.isNotEmpty) _explanation(q),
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
