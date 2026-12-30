import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/document_importer.dart';
import '../data/repositories/ad_repository.dart';
import '../models/ad.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Espace publicitaire : gestion locale des bannières / annonces.
class AdsScreen extends StatefulWidget {
  const AdsScreen({super.key});

  @override
  State<AdsScreen> createState() => _AdsScreenState();
}

class _AdsScreenState extends State<AdsScreen> {
  final _repo = AdRepository();
  List<Ad> _list = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final l = await _repo.all();
    setState(() {
      _list = l;
      _loading = false;
    });
  }

  Future<void> _edit({Ad? a}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AdForm(ad: a),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Ad a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('Supprimer « ${a.title} » ?'),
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
    if (ok == true) {
      await _repo.delete(a.id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Espace publicitaire')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Nouvelle annonce'),
      ),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Aucune annonce.\nAppuie sur « Nouvelle annonce ».',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                      itemCount: _list.length,
                      itemBuilder: (_, i) => _card(_list[i]),
                    )),
    );
  }

  Widget _card(Ad a) {
    final hasImg =
        (a.imagePath ?? '').isNotEmpty && File(a.imagePath!).existsSync();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _edit(a: a),
        onLongPress: () => _delete(a),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasImg)
              Image.file(File(a.imagePath!),
                  height: 140, width: double.infinity, fit: BoxFit.cover),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(a.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color:
                              (a.active ? AppTheme.successFill : AppTheme.muted)
                                  .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(a.active ? 'Active' : 'Inactive',
                            style: TextStyle(
                                fontSize: 11,
                                color: a.active
                                    ? AppTheme.success
                                    : AppTheme.muted,
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if ((a.body ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(a.body!,
                        style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                  ],
                  if ((a.link ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(a.link!,
                        style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdForm extends StatefulWidget {
  final Ad? ad;
  const _AdForm({this.ad});

  @override
  State<_AdForm> createState() => _AdFormState();
}

class _AdFormState extends State<_AdForm> {
  final _repo = AdRepository();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _body;
  late final TextEditingController _link;
  bool _active = true;
  String? _imagePath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final a = widget.ad;
    _title = TextEditingController(text: a?.title ?? '');
    _body = TextEditingController(text: a?.body ?? '');
    _link = TextEditingController(text: a?.link ?? '');
    _active = a?.active ?? true;
    _imagePath = a?.imagePath;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _link.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _pickImage() async {
    FilePickerResult? res;
    try {
      res = await FilePicker.platform.pickFiles(withData: false);
    } catch (e) {
      _snack('Sélecteur indisponible : $e');
      return;
    }
    if (res == null || res.files.isEmpty) return;
    final f = res.files.single;
    final ext = DocumentImporter.extensionOf(f.name);
    if (!['jpg', 'jpeg', 'png'].contains(ext)) {
      _snack('Choisis une image (jpg ou png).');
      return;
    }
    if (f.path == null) return;
    try {
      final saved = await DocumentImporter.saveCopy(f.path!, f.name);
      setState(() => _imagePath = saved);
    } catch (e) {
      _snack('Import impossible : $e');
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final base = widget.ad;
    final ad = Ad(
      id: base?.id ?? '',
      title: _title.text.trim(),
      body: _body.text.trim(),
      link: _link.text.trim(),
      imagePath: _imagePath,
      active: _active,
      createdAt: base?.createdAt,
    );
    if (base == null) {
      await _repo.add(ad);
    } else {
      await _repo.update(ad);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final hasImg =
        (_imagePath ?? '').isNotEmpty && File(_imagePath!).existsSync();
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, scroll) => Form(
          key: _formKey,
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                  widget.ad == null
                      ? 'Nouvelle annonce'
                      : 'Modifier l\'annonce',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(
                    labelText: 'Titre', border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Titre requis' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _body,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                    labelText: 'Texte de l\'annonce',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _link,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                    labelText: 'Lien (facultatif)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              if (hasImg)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(File(_imagePath!),
                      height: 150, width: double.infinity, fit: BoxFit.cover),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: Text(hasImg ? 'Changer l\'image' : 'Ajouter une image'),
                onPressed: _pickImage,
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Annonce active'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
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
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
