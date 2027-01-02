import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/premium_access.dart';
import '../data/sharing_service.dart';
import '../models/admin_question.dart';
import '../theme/app_theme.dart';
import '../widgets/exam_date.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';
import 'premium_screen.dart';

/// Questions du candidat à l'administrateur, et les réponses reçues.
class MyQuestionsScreen extends StatefulWidget {
  const MyQuestionsScreen({super.key});

  @override
  State<MyQuestionsScreen> createState() => _MyQuestionsScreenState();
}

class _MyQuestionsScreenState extends State<MyQuestionsScreen> {
  final _service = SharingService.instance;
  List<AdminQuestion>? _questions;
  bool _open = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final open = kPublicTest || await PremiumAccess.isOpen();
    List<AdminQuestion>? questions;
    String? error;
    try {
      questions = await _service?.myAdminQuestions() ?? const [];
      if (questions.any((q) => q.isAnswered && !q.seen)) {
        await _service!.seeAdminAnswers();
      }
    } on AccountException catch (failed) {
      error = failed.message;
    }
    if (!mounted) return;
    setState(() {
      _open = open;
      _questions = questions ?? _questions;
      _error = error;
    });
  }

  Future<void> _ask() async {
    final sent = await showDialog<bool>(
        context: context, builder: (_) => _AskDialog(service: _service!));
    if (sent != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Question envoyée. La réponse s\'affichera ici.')));
    await _load();
  }

  Future<void> _offers() async {
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
    if (mounted) await _load();
  }

  Future<void> _remove(AdminQuestion question) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer la question'),
        content: Text('« ${question.title} » sera supprimée.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retirer')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service!.deleteAdminQuestion(question.id);
    } on AccountException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final questions = _questions;
    return Scaffold(
      appBar: AppBar(title: const Text('Vos questions')),
      body: PageBody.narrow(
        child: questions == null && _error == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    _intro(questions ?? const []),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(_error!, style: TextStyle(color: AppTheme.warning)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                            onPressed: _load, child: const Text('Réessayer')),
                      ),
                    ],
                    for (final question in questions ?? const <AdminQuestion>[])
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: _question(question),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _intro(List<AdminQuestion> questions) {
    final waiting = questions.where((q) => !q.isAnswered).length;
    final full = waiting >= AdminQuestion.maxWaiting;
    return StudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTitle('Posez votre question à l\'administrateur'),
          const SizedBox(height: 6),
          Text(
              !_open
                  ? 'Les abonnés Premium peuvent interroger l\'administrateur '
                      'sur les cours et le concours. Lui seul lit la question, '
                      'et vous seul lisez sa réponse.'
                  : full
                      ? 'Vous avez $waiting questions sans réponse. Attendez '
                          'une réponse avant d\'en poser une autre.'
                      : 'Lui seul lit votre question, et vous seul lisez sa '
                          'réponse.',
              style: TextStyle(color: AppTheme.muted, height: 1.4)),
          const SizedBox(height: 12),
          if (_open)
            FilledButton(
                onPressed: full || _service == null ? null : _ask,
                child: const Text('Poser une question'))
          else
            FilledButton(
                onPressed: _offers, child: const Text('Voir les offres')),
        ],
      ),
    );
  }

  Widget _question(AdminQuestion question) => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: CardTitle(question.title)),
                if (!question.isAnswered)
                  IconButton(
                      tooltip: 'Retirer la question',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _remove(question),
                      icon: Icon(Icons.delete_outline,
                          size: 20, color: AppTheme.muted)),
              ],
            ),
            Text(question.question,
                style: TextStyle(color: AppTheme.ink, height: 1.4)),
            const SizedBox(height: 4),
            Text('Posée le ${longDate(question.askedAt)}',
                style: TextStyle(fontSize: 13, color: AppTheme.muted)),
            const Divider(height: 22),
            if (question.isAnswered) ...[
              Text('Réponse du ${longDate(question.answeredAt!)}',
                  style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.accent,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              SelectableText(question.answer,
                  style: TextStyle(color: AppTheme.ink, height: 1.45)),
            ] else
              Text('En attente de réponse',
                  style: TextStyle(fontSize: 13, color: AppTheme.muted)),
          ],
        ),
      );
}

/// Reste ouverte si l'envoi échoue : rien de ce qui est écrit n'est perdu.
class _AskDialog extends StatefulWidget {
  const _AskDialog({required this.service});

  final SharingService service;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  final _title = TextEditingController();
  final _question = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _question.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    String? message;
    try {
      await widget.service
          .askAdmin(title: _title.text, question: _question.text);
    } on AccountException catch (error) {
      message = error.message;
    }
    if (!mounted) return;
    if (message == null) return Navigator.pop(context, true);
    setState(() {
      _sending = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Poser une question'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _title,
                  maxLength: AdminQuestion.maxTitle,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      labelText: 'Sujet',
                      hintText: 'Ex. Garde à vue : la durée',
                      counterText: ''),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _question,
                  maxLength: AdminQuestion.maxQuestion,
                  minLines: 4,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration:
                      const InputDecoration(labelText: 'Votre question'),
                ),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: AppTheme.danger)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Envoi...' : 'Envoyer')),
        ],
      );
}
