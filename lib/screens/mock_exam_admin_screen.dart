import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/features.dart';
import '../data/ai_quiz_service.dart';
import '../data/document_importer.dart';
import '../data/repositories/mock_exam_repository.dart';
import '../data/repositories/past_paper_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../models/mock_exam.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'ai_settings_screen.dart';
import 'compose_exam_screen.dart';

const kMatieres = ['Matière Professionnelle', 'Culture Générale de la Police'];

/// Administration des épreuves de concours blanc : génération IA (inspirée des
/// annales), import de sujets, saisie, relecture et publication.
class MockExamAdminScreen extends StatefulWidget {
  final Cycle? initialCycle;
  const MockExamAdminScreen({super.key, this.initialCycle});

  @override
  State<MockExamAdminScreen> createState() => _MockExamAdminScreenState();
}

class _MockExamAdminScreenState extends State<MockExamAdminScreen> {
  final _repo = MockExamRepository();
  final _annales = PastPaperRepository();
  final _settings = SettingsRepository();

  late Cycle _cycle;
  String _matiere = kMatieres.first;
  String _concoursType = 'TOUS';
  List<MockExam> _exams = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _cycle = widget.initialCycle ?? Cycle.officier;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final e = await _repo.adminForCycle(_cycle.code);
    setState(() {
      _exams = e;
      _loading = false;
    });
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _openForm(
      {MockExam? exam,
      String? title,
      String? filePath,
      String? fileName}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MockExamFormScreen(
          exam: exam,
          cycle: _cycle,
          matiere: _matiere,
          initialTitle: title,
          initialFilePath: filePath,
          initialFileName: fileName,
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final service = await AiQuizService.resolve(_settings);
      if (service == null) {
        _snack(AiQuizService.notReady);
        return;
      }
      final annales = await _annales.adminForCycle(_cycle.code);
      final kw = _matiere.toLowerCase().contains('professionnelle')
          ? 'professionnelle'
          : 'culture';
      var relevant = annales
          .where((a) => (a.subject ?? '').toLowerCase().contains(kw))
          .toList();
      if (relevant.isEmpty) relevant = annales;
      if (relevant.isEmpty) {
        _snack('Aucune annale disponible pour inspirer la génération.');
        return;
      }
      final inspiration = relevant
          .map((a) =>
              '${a.title}\nENONCE: ${a.statement}\nCORRIGE: ${a.correction}')
          .join('\n\n=====\n\n');

      final gen = await service.generateExam(
        matiere: _matiere,
        cycle: _cycle.label,
        inspiration: inspiration,
      );
      final exam = MockExam(
        cycle: _cycle.code,
        subject: _matiere,
        title: (gen['title'] as String?)?.trim().isNotEmpty == true
            ? gen['title'] as String
            : 'Épreuve générée ($_matiere)',
        durationMins: (gen['duration_mins'] as int?) ?? 120,
        statement: (gen['statement'] as String?) ?? '',
        correction: (gen['correction'] as String?) ?? '',
        isDraft: true,
        concoursType: _concoursType,
      );
      await _repo.add(exam);
      _snack('Épreuve générée en brouillon. Relis-la puis publie-la.');
      await _load();
    } catch (e) {
      _snack('Échec de la génération : $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    FilePickerResult? res;
    try {
      res = await FilePicker.platform.pickFiles(withData: false);
    } catch (e) {
      _snack('Sélecteur indisponible : $e');
      return;
    }
    if (res == null || res.files.isEmpty) return;
    final file = res.files.single;
    final ext = DocumentImporter.extensionOf(file.name);
    if (!DocumentImporter.allowedExtensions.contains(ext)) {
      _snack('Format .$ext non pris en charge.');
      return;
    }
    if (file.size > DocumentImporter.maxBytes) {
      _snack(
          'Fichier trop volumineux (${DocumentImporter.humanSize(file.size)}).');
      return;
    }
    final path = file.path;
    if (path == null) {
      _snack('Chemin introuvable.');
      return;
    }
    _snack('Enregistrement du sujet…');
    String saved;
    try {
      saved = await DocumentImporter.saveCopy(path, file.name);
    } catch (e) {
      _snack('Enregistrement impossible : $e');
      return;
    }
    await _openForm(
      title: DocumentImporter.titleFromFileName(file.name),
      filePath: saved,
      fileName: file.name,
    );
  }

  Future<void> _view(MockExam e) async {
    if (e.filePath == null) return;
    final r = await OpenFilex.open(e.filePath!);
    if (r.type != ResultType.done && mounted) {
      _snack('Ouverture impossible : ${r.message}');
    }
  }

  Future<void> _download(MockExam e) async {
    if (e.filePath == null) return;
    await Share.shareXFiles([XFile(e.filePath!)], text: e.title);
  }

  Future<void> _confirmDelete(MockExam e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('Supprimer « ${e.title} » ?'),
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
    if (ok == true && e.id != null) {
      await _repo.delete(e.id!);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Gérer les épreuves'),
        actions: [
          if (canSetAi(context.watch<AppState>()))
            IconButton(
              tooltip: 'Réglages IA',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => aiSettingsPage())),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.edit_note),
        label: const Text('Saisir'),
      ),
      body: PageBody(
          child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            color: AppTheme.primary.withValues(alpha: 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<Cycle>(
                        initialValue: _cycle,
                        isExpanded: true,
                        decoration: _dd('Cycle'),
                        items: Cycle.values
                            .map((c) => DropdownMenuItem(
                                value: c, child: Text(c.label)))
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() => _cycle = v);
                          _load();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _matiere,
                  isExpanded: true,
                  decoration: _dd('Matière'),
                  items: kMatieres
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) => setState(() => _matiere = v ?? _matiere),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _concoursType,
                  isExpanded: true,
                  decoration: _dd('Concours'),
                  items: const [
                    DropdownMenuItem(
                        value: 'TOUS', child: Text('Les deux (Tous)')),
                    DropdownMenuItem(
                        value: 'PRO', child: Text('Professionnel')),
                    DropdownMenuItem(value: 'DIRECT', child: Text('Direct')),
                  ],
                  onChanged: (v) => setState(() => _concoursType = v ?? 'TOUS'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (kAiReady) ...[
                      Expanded(
                        child: FilledButton.icon(
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: AppTheme.onFill))
                              : const Icon(Icons.auto_awesome, size: 18),
                          label: Text(_busy ? 'Génération…' : 'Générer (IA)'),
                          onPressed: _busy ? null : _generate,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: const Text('Importer'),
                        onPressed: _import,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _exams.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Aucune épreuve pour ${_cycle.label}.\n'
                            'Génère par IA, importe un PDF, ou « Saisir ».',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.muted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _exams.length,
                        itemBuilder: (_, i) => _card(_exams[i]),
                      ),
          ),
        ],
      )),
    );
  }

  InputDecoration _dd(String label) => InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        isDense: true,
        filled: true,
        fillColor: AppTheme.card,
      );

  Widget _card(MockExam e) {
    final hasFile = (e.filePath ?? '').isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(e.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _openForm(exam: e)),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline, color: AppTheme.danger),
                    onPressed: () => _confirmDelete(e)),
              ],
            ),
            Text('${e.subject ?? ''} · ${e.durationMins} min',
                style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            Row(
              children: [
                if (e.isDraft)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text('Brouillon',
                        style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.warning,
                            fontWeight: FontWeight.w600)),
                  ),
                const Spacer(),
                if (e.isDraft)
                  TextButton.icon(
                    onPressed: () async {
                      await _repo.publish(e.id!);
                      _load();
                    },
                    icon: const Icon(Icons.publish_outlined, size: 18),
                    label: const Text('Publier'),
                  ),
              ],
            ),
            if (hasFile)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(38)),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text('Voir'),
                      onPressed: () => _view(e),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(38)),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Télécharger'),
                      onPressed: () => _download(e),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            // « Traiter » : passe le sujet en mode composition chronométrée.
            // Le corrigé reste masqué jusqu'à épuisement du temps imparti.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(40),
                    foregroundColor: AppTheme.primary),
                icon: const Icon(Icons.play_circle_outline, size: 18),
                label: const Text(
                    'Traiter (test chronométré · corrigé verrouillé)'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ComposeExamScreen(exam: e))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formulaire d'ajout / édition d'une épreuve.
class MockExamFormScreen extends StatefulWidget {
  final MockExam? exam;
  final Cycle cycle;
  final String matiere;
  final String? initialTitle;
  final String? initialFilePath;
  final String? initialFileName;
  const MockExamFormScreen({
    super.key,
    this.exam,
    required this.cycle,
    required this.matiere,
    this.initialTitle,
    this.initialFilePath,
    this.initialFileName,
  });

  @override
  State<MockExamFormScreen> createState() => _MockExamFormScreenState();
}

class _MockExamFormScreenState extends State<MockExamFormScreen> {
  final _repo = MockExamRepository();
  final _formKey = GlobalKey<FormState>();
  late Cycle _cycle;
  late String _matiere;
  late final TextEditingController _title;
  late final TextEditingController _duration;
  late final TextEditingController _statement;
  late final TextEditingController _correction;
  String? _filePath;
  String? _fileName;
  String _concoursType = 'TOUS';
  bool _isPremium = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.exam;
    _cycle = e != null ? CycleX.fromCode(e.cycle) : widget.cycle;
    _matiere = e?.subject ?? widget.matiere;
    if (!kMatieres.contains(_matiere)) _matiere = kMatieres.first;
    _title = TextEditingController(text: e?.title ?? widget.initialTitle ?? '');
    _duration =
        TextEditingController(text: (e?.durationMins ?? 120).toString());
    _statement = TextEditingController(text: e?.statement ?? '');
    _correction = TextEditingController(text: e?.correction ?? '');
    _filePath = e?.filePath ?? widget.initialFilePath;
    _fileName = e?.fileName ?? widget.initialFileName;
    _concoursType = e?.concoursType ?? 'TOUS';
    _isPremium = e?.isPremium ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _duration.dispose();
    _statement.dispose();
    _correction.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final exam = MockExam(
      id: widget.exam?.id,
      cycle: _cycle.code,
      subject: _matiere,
      title: _title.text.trim(),
      durationMins: int.tryParse(_duration.text.trim()) ?? 120,
      statement: _statement.text.trim(),
      correction: _correction.text.trim(),
      filePath: _filePath,
      fileName: _fileName,
      isDraft: widget.exam?.isDraft ?? false,
      concoursType: _concoursType,
      isPremium: _isPremium,
    );
    if (exam.id == null) {
      await _repo.add(exam);
    } else {
      await _repo.update(exam);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.exam != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(isEdit ? 'Modifier l\'épreuve' : 'Nouvelle épreuve')),
      body: PageBody(
          child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<Cycle>(
              initialValue: _cycle,
              decoration: const InputDecoration(
                  labelText: 'Cycle', border: OutlineInputBorder()),
              items: Cycle.values
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                  .toList(),
              onChanged: (v) => setState(() => _cycle = v ?? _cycle),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _matiere,
              decoration: const InputDecoration(
                  labelText: 'Matière', border: OutlineInputBorder()),
              items: kMatieres
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (v) => setState(() => _matiere = v ?? _matiere),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _concoursType,
              decoration: const InputDecoration(
                  labelText: 'Concours', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'TOUS', child: Text('Les deux (Tous)')),
                DropdownMenuItem(value: 'PRO', child: Text('Professionnel')),
                DropdownMenuItem(value: 'DIRECT', child: Text('Direct')),
              ],
              onChanged: (v) => setState(() => _concoursType = v ?? 'TOUS'),
            ),
            const SizedBox(height: 8),
            if (context.read<AppState>().isAdmin)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Réservé au Premium'),
                subtitle: const Text(
                    'Les autres candidats voient seulement le titre'),
                value: _isPremium,
                onChanged: (value) => setState(() => _isPremium = value),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                  labelText: 'Titre', border: OutlineInputBorder()),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Titre requis' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _duration,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Durée (minutes)', border: OutlineInputBorder()),
            ),
            if (_fileName != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.attach_file, size: 18, color: AppTheme.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Sujet joint : $_fileName',
                        style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _statement,
              decoration: const InputDecoration(
                  labelText: 'Énoncé',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 4,
              maxLines: 14,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Énoncé requis (ou joins un PDF)'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _correction,
              decoration: const InputDecoration(
                  labelText: 'Corrigé (facultatif)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 3,
              maxLines: 14,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppTheme.onFill))
                  : const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      )),
    );
  }
}
