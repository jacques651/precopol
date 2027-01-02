import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../data/repositories/mock_exam_repository.dart';
import '../models/enums.dart';
import '../models/mock_exam.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_gate.dart';
import '../widgets/study_widgets.dart';
import 'compose_exam_screen.dart';
import 'exam_screen.dart';
import 'generate_subject_screen.dart';
import 'saved_subjects_screen.dart';
import '../models/library.dart';
import '../widgets/trainer_contents_card.dart';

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
    final e = await _repo.forCycle(cycle,
        concoursType: st.concoursType?.code ?? 'TOUS');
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
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Examens blancs'),
        actions: [
          if (kAiReady)
            IconButton(
              tooltip: 'Mes sujets générés',
              icon: const Icon(Icons.bookmark_outline),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const SavedSubjectsScreen())),
            ),
        ],
      ),
      body: PageBody.narrow(
          child: Column(
        children: [
          const TrainerContentsCard(LibrarySpace.exams),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const IconTile(Icons.fact_check_outlined),
                title: const Text('Examen blanc en QCM',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Une note sur 20 par épreuve. Moins de 7 '
                    'à une épreuve est éliminatoire.'),
                trailing: Icon(Icons.play_arrow, color: AppTheme.accent),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const ExamScreen())),
              ),
            ),
          ),
          if (kAiReady)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.fill,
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
                                  size: 56, color: AppTheme.muted),
                              const SizedBox(height: 12),
                              Text(
                                kAiReady
                                    ? 'Aucune épreuve disponible.\nTouchez '
                                        '« Générer un sujet inédit » pour en '
                                        'créer une.'
                                    : 'Aucune épreuve rédigée pour le moment.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppTheme.muted),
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
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primary)),
                            ),
                            for (final e in bySubject[sub]!) _card(e),
                          ],
                        ],
                      ),
          ),
        ],
      )),
    );
  }

  Widget _card(MockExam e) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => e.isPremium
                    ? _ReservedExam(exam: e)
                    : ComposeExamScreen(exam: e)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.assignment_outlined,
                  color: AppTheme.primary, size: 30),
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
                        style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                  ],
                ),
              ),
              if (e.isPremium) const PremiumBadge(),
              Icon(Icons.play_arrow, color: AppTheme.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// Épreuve réservée au Premium : le minuteur ne démarre qu'une fois ouverte.
class _ReservedExam extends StatefulWidget {
  const _ReservedExam({required this.exam});

  final MockExam exam;

  @override
  State<_ReservedExam> createState() => _ReservedExamState();
}

class _ReservedExamState extends State<_ReservedExam> {
  late MockExam _exam = widget.exam;

  Future<void> _reload() async {
    final fresh = await MockExamRepository().byId(_exam.id!);
    if (fresh != null && mounted) setState(() => _exam = fresh);
  }

  @override
  Widget build(BuildContext context) => PremiumGate(
        reserved: true,
        received: !_exam.premiumLocked,
        what: 'Cet examen blanc',
        onReceived: _reload,
        child: (_) => ComposeExamScreen(exam: _exam),
        closed: (card) => Scaffold(
          appBar: AppBar(title: Text(_exam.title)),
          body: PageBody.narrow(
              child: ListView(
                  padding: const EdgeInsets.all(16), children: [card])),
        ),
      );
}
