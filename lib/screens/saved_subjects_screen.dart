import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/ai_exam_repository.dart';
import '../models/ai_generated_exam.dart';
import '../models/mock_exam.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'compose_exam_screen.dart';

/// Sujets inédits enregistrés par le candidat.
class SavedSubjectsScreen extends StatefulWidget {
  const SavedSubjectsScreen({super.key});

  @override
  State<SavedSubjectsScreen> createState() => _SavedSubjectsScreenState();
}

class _SavedSubjectsScreenState extends State<SavedSubjectsScreen> {
  final _repo = AiExamRepository();
  List<AiGeneratedExam> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = context.read<AppState>().user?.id ?? 'local';
    final list = await _repo.forUser(uid);
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  void _compose(AiGeneratedExam e) {
    final exam = MockExam(
      cycle: e.cycle,
      subject: e.subject,
      title: e.title,
      durationMins: e.subject == 'Sujet complet' ? 240 : 120,
      statement: e.statement,
      correction: e.correction,
    );
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => ComposeExamScreen(exam: exam)));
  }

  Future<void> _delete(AiGeneratedExam e) async {
    await _repo.delete(e.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Mes sujets générés')),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Aucun sujet enregistré. Génère un sujet inédit et '
                          'appuie sur « Enregistrer ».',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _items.length,
                      itemBuilder: (_, i) {
                        final e = _items[i];
                        final d = e.createdAt
                            .toIso8601String()
                            .substring(0, 16)
                            .replaceAll('T', ' ');
                        return Card(
                          child: ListTile(
                            leading: Icon(Icons.auto_awesome,
                                color: AppTheme.accent),
                            title: Text(e.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            subtitle: Text('${e.subject} · $d',
                                style: TextStyle(
                                    fontSize: 12, color: AppTheme.muted)),
                            trailing: IconButton(
                              icon: Icon(Icons.delete_outline,
                                  color: AppTheme.danger),
                              onPressed: () => _delete(e),
                            ),
                            onTap: () => _compose(e),
                          ),
                        );
                      },
                    )),
    );
  }
}
