import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../data/account_service.dart';
import '../config/public_test.dart';
import '../data/ai_quiz_service.dart';
import '../data/local_subject_generator.dart';
import '../data/repositories/ai_exam_repository.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/past_paper_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/ai_generated_exam.dart';
import '../models/enums.dart';
import '../models/knowledge_entry.dart';
import '../models/mock_exam.dart';
import '../models/past_paper.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'compose_exam_screen.dart';

const _kMatieres = ['Matière Professionnelle', 'Culture Générale de la Police'];

/// Générateur de sujets inédits (candidat) : fondé sur la banque de données,
/// inspiré du style des annales. Chaque sujet est enregistré automatiquement.
class GenerateSubjectScreen extends StatefulWidget {
  const GenerateSubjectScreen({super.key});

  @override
  State<GenerateSubjectScreen> createState() => _GenerateSubjectScreenState();
}

class _GenerateSubjectScreenState extends State<GenerateSubjectScreen> {
  final _settings = SettingsRepository();
  final _annales = PastPaperRepository();
  final _knowledge = KnowledgeRepository();
  final _saved = AiExamRepository();
  final _localGenerator = const LocalSubjectGenerator();

  bool _complet = false;
  String _matiere = _kMatieres.first;
  bool _busy = false;
  bool _refining = false;
  final _instructions = TextEditingController();
  final _refine = TextEditingController();

  String? _title;
  String? _statement;
  String? _correction;
  String _subjectLabel = '';

  @override
  void dispose() {
    _instructions.dispose();
    _refine.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Pourquoi le serveur n'a pas généré le dernier sujet.
  String? _serverRefusal;

  Future<AiQuizService?> _svc() async {
    final service = await AiQuizService.resolve(_settings);
    if (service == null) _snack(AiQuizService.notReady);
    return service;
  }

  /// Un corrigé réservé au Premium ne doit pas ressortir dans un sujet.
  Future<List<PastPaper>> _openPapers(Cycle cycle, String type) async => [
        for (final paper in await _annales.forCycle(cycle, concoursType: type))
          if (kPublicTest || !paper.isPremium) paper,
      ];

  /// Style/format : anciens sujets & corrigés du cycle.
  Future<String> _inspiration(Cycle cycle, String type, String matiere) async {
    final papers = await _openPapers(cycle, type);
    final kw = matiere.toLowerCase().contains('professionnelle')
        ? 'professionnelle'
        : 'culture';
    var rel = papers
        .where((p) => (p.subject ?? '').toLowerCase().contains(kw))
        .toList();
    if (rel.isEmpty) rel = papers;
    return rel
        .map((p) =>
            '${p.title}\nENONCE: ${p.statement}\nCORRIGE: ${p.correction}')
        .join('\n\n=====\n\n');
  }

  /// Fondement juridique : textes de la banque de données.
  Future<String> _sources() async {
    final entries = await _knowledge.search();
    return entries
        .map((e) => '${e.title}\n${e.content}')
        .where((t) => t.trim().isNotEmpty)
        .join('\n\n---\n\n');
  }

  Future<void> _autoSave() async {
    if (_statement == null) return;
    final st = context.read<AppState>();
    await _saved.save(AiGeneratedExam(
      id: const Uuid().v4(),
      userId: st.user?.id ?? 'local',
      cycle: (st.cycle ?? Cycle.officier).code,
      concoursType: st.concoursType?.code ?? 'PRO',
      subject: _subjectLabel,
      title: _title ?? 'Sujet inédit',
      statement: _statement ?? '',
      correction: _correction ?? '',
      createdAt: DateTime.now(),
    ));
  }

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final st = context.read<AppState>();
      final cycle = st.cycle ?? Cycle.officier;
      final type = st.concoursType?.code ?? 'PRO';
      final service = await AiQuizService.resolve(_settings);
      _serverRefusal = null;
      final annales = await _openPapers(cycle, type);
      final localSources = await _knowledge.search();
      final sources = await _sources();

      if (_complet) {
        final sb = StringBuffer();
        final sc = StringBuffer();
        for (final m in _kMatieres) {
          final g = await _generateOne(
            service: service,
            cycle: cycle,
            type: type,
            matiere: m,
            sources: sources,
            annales: annales,
            localSources: localSources,
          );
          sb.writeln('===== ÉPREUVE : $m =====');
          sb.writeln(g['statement'] ?? '');
          sb.writeln();
          sc.writeln('===== CORRIGÉ : $m =====');
          sc.writeln(g['correction'] ?? '');
          sc.writeln();
        }
        setState(() {
          _title = 'Sujet complet inédit (${cycle.label})';
          _statement = sb.toString().trim();
          _correction = sc.toString().trim();
          _subjectLabel = 'Sujet complet';
        });
      } else {
        final g = await _generateOne(
          service: service,
          cycle: cycle,
          type: type,
          matiere: _matiere,
          sources: sources,
          annales: annales,
          localSources: localSources,
        );
        setState(() {
          _title = g['title']?.trim().isNotEmpty == true
              ? g['title']!
              : 'Sujet inédit · $_matiere';
          _statement = g['statement'] ?? '';
          _correction = g['correction'] ?? '';
          _subjectLabel = _matiere;
        });
      }
      await _autoSave();
      _snack(service == null || _serverRefusal != null
          ? '${_serverRefusal == null ? '' : '$_serverRefusal '}'
              'Sujet hors ligne généré et enregistré dans « Mes sujets ». '
              'Vérifiez les références avant diffusion.'
          : 'Sujet généré et enregistré dans « Mes sujets ».');
    } catch (e) {
      _snack('Échec de la génération : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Map<String, String>> _generateOne({
    required AiQuizService? service,
    required Cycle cycle,
    required String type,
    required String matiere,
    required String sources,
    required List<PastPaper> annales,
    required List<KnowledgeEntry> localSources,
  }) async {
    if (service != null && _serverRefusal == null) {
      final inspiration = await _inspiration(cycle, type, matiere);
      try {
        final generated = await service.generateOriginalExam(
          matiere: matiere,
          cycle: cycle.label,
          inspiration: inspiration,
          sources: sources,
          instructions: _instructions.text,
        );
        return generated
            .map((key, value) => MapEntry(key, value?.toString() ?? ''));
      } on AccountException catch (error) {
        // Sans Internet ou limite atteinte : le sujet est composé sur place.
        _serverRefusal = error.message;
      }
    }

    return _localGenerator.generate(
      matiere: matiere,
      cycle: cycle.label,
      annales: annales,
      sources: localSources,
      instructions: _instructions.text,
    );
  }

  /// Traiter : composition chronométrée ; le corrigé se déverrouille à la fin
  /// du temps (géré par ComposeExamScreen).
  void _traiter() {
    final st = context.read<AppState>();
    final exam = MockExam(
      cycle: (st.cycle ?? Cycle.officier).code,
      subject: _subjectLabel,
      title: _title ?? 'Sujet inédit',
      durationMins: _complet ? 240 : 120,
      statement: _statement ?? '',
      correction: _correction ?? '',
    );
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => ComposeExamScreen(exam: exam)));
  }

  Future<void> _applyRefine() async {
    final instr = _refine.text.trim();
    if (instr.isEmpty || _statement == null || _refining) return;
    setState(() => _refining = true);
    try {
      final svc = await _svc();
      if (svc == null) return;
      if (!mounted) return;
      final st = context.read<AppState>();
      final g = await svc.refineExam(
        cycle: (st.cycle ?? Cycle.officier).label,
        matiere: _subjectLabel,
        statement: _statement!,
        correction: _correction ?? '',
        instruction: instr,
      );
      setState(() {
        if ((g['title'] as String?)?.trim().isNotEmpty == true) {
          _title = g['title'] as String;
        }
        _statement = (g['statement'] as String?) ?? _statement;
        _correction = (g['correction'] as String?) ?? _correction;
        _refine.clear();
      });
      await _autoSave();
      _snack('Sujet affiné et enregistré.');
    } catch (e) {
      _snack('Échec : $e');
    } finally {
      if (mounted) setState(() => _refining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasResult = _statement != null;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Générer un sujet inédit')),
      body: PageBody.narrow(
          child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'L\'IA crée un sujet original : le contenu est fondé sur les textes '
            'de la banque de données, et la forme s\'inspire des anciens sujets '
            'et corrigés. Chaque sujet est enregistré dans « Mes sujets ».',
            style: TextStyle(fontSize: 13, color: AppTheme.muted),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sujet complet (les deux matières)'),
            subtitle: const Text('Sinon, cible une seule matière'),
            value: _complet,
            onChanged: (v) => setState(() => _complet = v),
          ),
          if (!_complet) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _matiere,
              isExpanded: true,
              decoration: const InputDecoration(
                  labelText: 'Matière', border: OutlineInputBorder()),
              items: _kMatieres
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (v) => setState(() => _matiere = v ?? _matiere),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _instructions,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Consignes pour l\'IA (facultatif)',
              hintText:
                  'Ex. centre le cas pratique sur la garde à vue ; niveau difficile',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppTheme.onFill))
                : const Icon(Icons.auto_awesome),
            label: Text(_busy ? 'Génération en cours…' : 'Générer'),
            onPressed: _busy ? null : _generate,
          ),
          if (hasResult) ...[
            const Divider(height: 32),
            Text(_title ?? '',
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary)),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.bookmark, size: 14, color: AppTheme.muted),
                const SizedBox(width: 4),
                Text('Enregistré dans « Mes sujets »',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted)),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50)),
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Traiter le sujet (chronométré)'),
              onPressed: _traiter,
            ),
            const SizedBox(height: 6),
            Text(
              'Le corrigé n\'est visible qu\'à la fin du temps imparti.',
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
            const SizedBox(height: 16),
            Text('Énoncé',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.accent)),
            const SizedBox(height: 6),
            SelectableText(_statement ?? '',
                style: const TextStyle(fontSize: 14, height: 1.5)),
            const SizedBox(height: 18),
            Text('Affiner avec l\'IA',
                style: TextStyle(
                    fontWeight: FontWeight.w700, color: AppTheme.accent)),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _refine,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText:
                          'Ex. rends-le plus difficile, ajoute une question…',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FloatingActionButton.small(
                  heroTag: 'refine',
                  onPressed: _refining ? null : _applyRefine,
                  child: _refining
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: AppTheme.onFill))
                      : const Icon(Icons.send),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ],
      )),
    );
  }
}
