import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/sharing_service.dart';
import '../models/admin_question.dart';
import '../theme/app_theme.dart';
import 'exam_date.dart';
import 'study_widgets.dart';

/// Questions des abonnés Premium, et la réponse de l'administrateur.
class AdminQuestions extends StatefulWidget {
  const AdminQuestions({super.key, this.onWaiting});

  /// Nombre de questions sans réponse, à chaque lecture.
  final ValueChanged<int>? onWaiting;

  @override
  State<AdminQuestions> createState() => _AdminQuestionsState();
}

class _AdminQuestionsState extends State<AdminQuestions> {
  final _service = SharingService.instance;
  final _answer = TextEditingController();
  List<AdminQuestion>? _questions;
  String? _error;
  String? _openId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<AdminQuestion>? questions;
    String? error;
    try {
      questions = await _service?.adminQuestions() ?? const [];
    } on AccountException catch (failed) {
      error = failed.message;
    }
    if (!mounted) return;
    setState(() {
      _questions = questions ?? _questions;
      _error = error;
    });
    if (questions != null) {
      widget.onWaiting?.call(questions.where((q) => !q.isAnswered).length);
    }
  }

  void _toggle(AdminQuestion question) => setState(() {
        _openId = _openId == question.id ? null : question.id;
        _answer.text = question.answer;
      });

  Future<void> _act(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    var message = done;
    try {
      await action();
      _openId = null;
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete(AdminQuestion question) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la question'),
        content: Text('« ${question.title} » et sa réponse disparaîtront aussi '
            'chez ${question.userName}.'),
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
    if (confirmed == true && mounted) {
      await _act(() => _service!.deleteAdminQuestion(question.id),
          'Question supprimée.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    if (questions == null && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Text(
              'Questions des abonnés Premium. Seul le candidat qui l\'a posée '
              'voit votre réponse.',
              style: TextStyle(color: AppTheme.muted)),
          const SizedBox(height: 14),
          if (_error != null) ...[
            Text(_error!, style: TextStyle(color: AppTheme.warning)),
            Align(
              alignment: Alignment.centerLeft,
              child:
                  TextButton(onPressed: _load, child: const Text('Réessayer')),
            ),
          ] else if (questions!.isEmpty)
            const StudyCard(
                child: Text('Aucune question pour le moment. Elles '
                    's\'afficheront ici, les plus anciennes d\'abord.')),
          for (final question in questions ?? const <AdminQuestion>[])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _card(question),
            ),
        ],
      ),
    );
  }

  Widget _card(AdminQuestion question) {
    final open = question.id == _openId;
    return StudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(child: CardTitle(question.title)),
            Text(question.isAnswered ? 'Répondu' : 'À répondre',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: question.isAnswered
                        ? AppTheme.muted
                        : AppTheme.warning)),
          ]),
          Text('${question.userName} · ${longDate(question.askedAt)}',
              style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          const SizedBox(height: 8),
          SelectableText(question.question,
              style: TextStyle(color: AppTheme.ink, height: 1.4)),
          if (question.isAnswered && !open) ...[
            const SizedBox(height: 8),
            Text('Votre réponse : ${question.answer}',
                style: TextStyle(color: AppTheme.muted, height: 1.4)),
          ],
          const SizedBox(height: 12),
          if (open) ...[
            TextField(
              controller: _answer,
              maxLength: AdminQuestion.maxAnswer,
              minLines: 3,
              maxLines: 10,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Votre réponse'),
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (open) ...[
                FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _act(
                            () => _service!
                                .answerAdminQuestion(question.id, _answer.text),
                            'Réponse envoyée à ${question.userName}.'),
                    child: const Text('Envoyer la réponse')),
                TextButton(
                    onPressed: () => _toggle(question),
                    child: const Text('Annuler')),
              ] else ...[
                OutlinedButton(
                    onPressed: _busy ? null : () => _toggle(question),
                    child: Text(question.isAnswered
                        ? 'Corriger la réponse'
                        : 'Répondre')),
                TextButton(
                    onPressed: _busy ? null : () => _delete(question),
                    child: const Text('Supprimer')),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
