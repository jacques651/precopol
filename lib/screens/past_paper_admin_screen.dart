import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../data/document_importer.dart';
import '../data/repositories/past_paper_repository.dart';
import '../models/enums.dart';
import '../models/past_paper.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Administration des anciens sujets & corrigés, par cycle.
class PastPaperAdminScreen extends StatefulWidget {
  final Cycle? initialCycle;
  const PastPaperAdminScreen({super.key, this.initialCycle});

  @override
  State<PastPaperAdminScreen> createState() => _PastPaperAdminScreenState();
}

class _PastPaperAdminScreenState extends State<PastPaperAdminScreen> {
  final _repo = PastPaperRepository();
  late Cycle _cycle;
  List<PastPaper> _papers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _cycle = widget.initialCycle ?? Cycle.officier;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final p = await _repo.adminForCycle(_cycle.code);
    setState(() {
      _papers = p;
      _loading = false;
    });
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _openForm(
      {PastPaper? paper,
      String? title,
      String? filePath,
      String? fileName}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PastPaperFormScreen(
          paper: paper,
          cycle: _cycle,
          initialTitle: title,
          initialFilePath: filePath,
          initialFileName: fileName,
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _importDocument() async {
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
          'Fichier trop volumineux (${DocumentImporter.humanSize(file.size)}). '
          'Limite : ${DocumentImporter.maxSizeMb} Mo.');
      return;
    }
    final path = file.path;
    if (path == null) {
      _snack('Chemin introuvable.');
      return;
    }
    _snack('Enregistrement du document…');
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

  Future<void> _view(PastPaper p) async {
    if (p.filePath == null) return;
    final res = await OpenFilex.open(p.filePath!);
    if (res.type != ResultType.done && mounted) {
      _snack('Ouverture impossible : ${res.message}');
    }
  }

  Future<void> _download(PastPaper p) async {
    if (p.filePath == null) return;
    await Share.shareXFiles([XFile(p.filePath!)], text: p.title);
  }

  Future<void> _confirmDelete(PastPaper p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('Supprimer « ${p.title} » ?'),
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
    if (ok == true && p.id != null) {
      await _repo.delete(p.id!);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Gérer les sujets & corrigés')),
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
                const Text('Cycle',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                DropdownButtonFormField<Cycle>(
                  initialValue: _cycle,
                  isExpanded: true,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.badge_outlined),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                    filled: true,
                    fillColor: AppTheme.card,
                  ),
                  items: Cycle.values
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() => _cycle = v);
                    _load();
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Importer un sujet / corrigé (PDF)'),
                    onPressed: _importDocument,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _papers.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Aucun sujet pour ${_cycle.label}.\n'
                            'Importez un PDF ou appuyez sur « Saisir ».',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.muted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _papers.length,
                        itemBuilder: (_, i) => _card(_papers[i]),
                      ),
          ),
        ],
      )),
    );
  }

  Widget _card(PastPaper p) {
    final hasFile = (p.filePath ?? '').isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(p.title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _openForm(paper: p)),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline, color: AppTheme.danger),
                    onPressed: () => _confirmDelete(p)),
              ],
            ),
            Text('${p.year}${p.subject != null ? ' · ${p.subject}' : ''}',
                style: TextStyle(fontSize: 12, color: AppTheme.muted)),
            if (hasFile) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(40)),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: const Text('Voir'),
                      onPressed: () => _view(p),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(40)),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Télécharger'),
                      onPressed: () => _download(p),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Formulaire d'ajout / édition d'un sujet & corrigé.
class PastPaperFormScreen extends StatefulWidget {
  final PastPaper? paper;
  final Cycle cycle;
  final String? initialTitle;
  final String? initialFilePath;
  final String? initialFileName;
  const PastPaperFormScreen({
    super.key,
    this.paper,
    required this.cycle,
    this.initialTitle,
    this.initialFilePath,
    this.initialFileName,
  });

  @override
  State<PastPaperFormScreen> createState() => _PastPaperFormScreenState();
}

class _PastPaperFormScreenState extends State<PastPaperFormScreen> {
  final _repo = PastPaperRepository();
  final _formKey = GlobalKey<FormState>();
  late Cycle _cycle;
  late final TextEditingController _year;
  late final TextEditingController _title;
  late final TextEditingController _subject;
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
    final p = widget.paper;
    _cycle = p != null ? CycleX.fromCode(p.cycleRestrict) : widget.cycle;
    _year = TextEditingController(
        text: (p?.year ?? DateTime.now().year).toString());
    _title = TextEditingController(text: p?.title ?? widget.initialTitle ?? '');
    _subject = TextEditingController(text: p?.subject ?? '');
    _statement = TextEditingController(text: p?.statement ?? '');
    _correction = TextEditingController(text: p?.correction ?? '');
    _filePath = p?.filePath ?? widget.initialFilePath;
    _fileName = p?.fileName ?? widget.initialFileName;
    _concoursType = p?.concoursType ?? 'TOUS';
    _isPremium = p?.isPremium ?? false;
  }

  @override
  void dispose() {
    _year.dispose();
    _title.dispose();
    _subject.dispose();
    _statement.dispose();
    _correction.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final paper = PastPaper(
      id: widget.paper?.id,
      year: int.tryParse(_year.text.trim()) ?? DateTime.now().year,
      title: _title.text.trim(),
      cycleRestrict: _cycle.code,
      subject: _subject.text.trim().isEmpty ? null : _subject.text.trim(),
      statement: _statement.text.trim(),
      correction: _correction.text.trim(),
      filePath: _filePath,
      fileName: _fileName,
      concoursType: _concoursType,
      isPremium: _isPremium,
    );
    if (paper.id == null) {
      await _repo.add(paper);
    } else {
      await _repo.update(paper);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.paper != null;
    return Scaffold(
      appBar:
          AppBar(title: Text(isEdit ? 'Modifier un sujet' : 'Nouveau sujet')),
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
            TextFormField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Année (session)', border: OutlineInputBorder()),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                if (n == null || n < 1990 || n > 2100) return 'Année invalide';
                return null;
              },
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
              controller: _subject,
              decoration: const InputDecoration(
                  labelText: 'Épreuve / matière (facultatif)',
                  border: OutlineInputBorder()),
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
            if (_fileName != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.attach_file, size: 18, color: AppTheme.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Document joint : $_fileName',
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
                  labelText: 'Énoncé (facultatif)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 3,
              maxLines: 10,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _correction,
              decoration: const InputDecoration(
                  labelText: 'Corrigé (facultatif)',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder()),
              minLines: 3,
              maxLines: 12,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Corrigé réservé au Premium'),
              subtitle: const Text('L\'énoncé reste visible par tous'),
              value: _isPremium,
              onChanged: (value) => setState(() => _isPremium = value),
            ),
            const SizedBox(height: 12),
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
