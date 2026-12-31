import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/learning_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Programme du concours choisi par le candidat.
class ProgramScreen extends StatefulWidget {
  const ProgramScreen({super.key});

  @override
  State<ProgramScreen> createState() => _ProgramScreenState();
}

class _ProgramScreenState extends State<ProgramScreen> {
  List<ProgramNode>? _subjects;
  String? _profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = context.watch<AppState>();
    final type = state.concoursType ?? ConcoursType.professionnel;
    final cycle = state.cycle ?? Cycle.officier;
    final profile = '${type.code}/${cycle.code}';
    if (profile == _profile) return;
    _profile = profile;
    LearningRepository().forCandidate(type, cycle).then((subjects) {
      if (mounted && profile == _profile) setState(() => _subjects = subjects);
    });
  }

  Widget _module(ProgramNode module) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(module.name,
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.ink)),
            for (final chapter in module.children)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 12),
                child: Text('· ${chapter.name}',
                    style: TextStyle(color: AppTheme.muted, height: 1.35)),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final subjects = _subjects;
    return Scaffold(
      appBar: AppBar(title: const Text('Programme du concours')),
      body: PageBody.narrow(
        child: subjects == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (subjects.isEmpty)
                    Text(
                        'Le programme de votre concours n\'est pas encore '
                        'publié.',
                        style: TextStyle(color: AppTheme.muted)),
                  for (final subject in subjects)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: subject.children.isEmpty
                          ? ListTile(title: Text(subject.name, style: _title))
                          : ExpansionTile(
                              title: Text(subject.name, style: _title),
                              shape: const Border(),
                              childrenPadding:
                                  const EdgeInsets.fromLTRB(16, 0, 16, 4),
                              children: [
                                for (final module in subject.children)
                                  _module(module),
                              ],
                            ),
                    ),
                ],
              ),
      ),
    );
  }

  static const _title = TextStyle(fontWeight: FontWeight.w800);
}
