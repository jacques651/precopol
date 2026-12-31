import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/document_importer.dart';
import '../data/repositories/ad_repository.dart';
import '../models/ad.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Annonces du formateur. Avec le serveur, elles paraissent sur l'accueil des
/// candidats une fois validées ; sinon elles restent sur l'appareil.
class AdsScreen extends StatefulWidget {
  const AdsScreen({super.key, this.review = false});

  /// Page de l'administrateur : toutes les annonces, à valider ou refuser.
  final bool review;

  @override
  State<AdsScreen> createState() => _AdsScreenState();
}

class _AdsScreenState extends State<AdsScreen> {
  final _repo = AdRepository();
  List<Ad> _list = [];
  bool _loading = true;
  String? _error;

  AccountService? get _server => AccountService.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list =
          await (_server?.managedAds(mine: !widget.review) ?? _repo.all());
      if (!mounted) return;
      setState(() {
        _list = list;
        _error = null;
        _loading = false;
      });
    } on AccountException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  /// Envoie un changement au serveur, puis relit la liste.
  Future<void> _send(Future<void> Function() action) async {
    try {
      await action();
    } on AccountException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
    if (mounted) await _load();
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
    if (ok == true && mounted) {
      await _send(() => _server?.deleteAd(a.id) ?? _repo.delete(a.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text(widget.review ? 'Annonces' : 'Promotion')),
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
                          _error ??
                              'Aucune annonce.\nAppuyez sur « Nouvelle annonce ».',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                      itemCount: _list.length + 1,
                      itemBuilder: (_, i) => i > 0
                          ? _card(_list[i - 1])
                          : Padding(
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                              child: Text(
                                  _server == null
                                      ? 'Ces annonces restent sur cet appareil.'
                                      : widget.review
                                          ? 'Une annonce validée s\'affiche sur '
                                              'l\'accueil des candidats.'
                                          : 'Vos annonces s\'affichent sur '
                                              'l\'accueil des candidats après '
                                              'validation par l\'administrateur.',
                                  style: TextStyle(color: AppTheme.muted)),
                            ),
                    )),
    );
  }

  (String, Color, Color) _state(Ad a) => switch (a.status) {
        'PENDING' => ('À valider', AppTheme.warning, AppTheme.warning),
        'REFUSED' => ('Refusée', AppTheme.danger, AppTheme.danger),
        _ when a.active => ('Active', AppTheme.successFill, AppTheme.success),
        _ => ('Inactive', AppTheme.muted, AppTheme.muted),
      };

  Widget _card(Ad a) {
    final (label, fill, ink) = _state(a);
    final canEdit = !widget.review;
    final hasImg =
        (a.imagePath ?? '').isNotEmpty && File(a.imagePath!).existsSync();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canEdit ? () => _edit(a: a) : null,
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
                          color: fill.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(label,
                            style: TextStyle(
                                fontSize: 11,
                                color: ink,
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if (widget.review && a.author != null)
                    Text(a.author!,
                        style: TextStyle(fontSize: 13, color: AppTheme.muted)),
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
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (widget.review && a.status != 'PUBLISHED')
                      FilledButton(
                          onPressed: () => _send(
                              () => _server!.reviewAd(a.id, approved: true)),
                          child: const Text('Valider')),
                    if (widget.review && a.status != 'REFUSED')
                      OutlinedButton(
                          onPressed: () => _send(
                              () => _server!.reviewAd(a.id, approved: false)),
                          child: const Text('Refuser')),
                    if (canEdit)
                      OutlinedButton(
                          onPressed: () => _edit(a: a),
                          child: const Text('Modifier')),
                    TextButton(
                        onPressed: () => _delete(a),
                        child: const Text('Supprimer')),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool isWebLink(String link) {
  final uri = Uri.tryParse(link.trim());
  return uri != null &&
      (uri.isScheme('https') || uri.isScheme('http')) &&
      uri.host.isNotEmpty;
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
    try {
      if (AccountService.instance case final server?) {
        await server.saveAd(ad);
      } else if (base == null) {
        await _repo.add(ad);
      } else {
        await _repo.update(ad);
      }
    } on AccountException catch (error) {
      if (mounted) setState(() => _saving = false);
      _snack(error.message);
      return;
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
                maxLength: 100,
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
                maxLength: 1000,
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
                    hintText: 'https://…',
                    border: OutlineInputBorder()),
                validator: (v) => (v ?? '').trim().isEmpty || isWebLink(v!)
                    ? null
                    : 'Le lien doit commencer par https://',
              ),
              const SizedBox(height: 12),
              if (hasImg)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(File(_imagePath!),
                      height: 150, width: double.infinity, fit: BoxFit.cover),
                ),
              const SizedBox(height: 8),
              // L'image resterait sur cet appareil. Un navigateur ne la garde pas.
              if (AccountService.instance == null && !kIsWeb)
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label:
                      Text(hasImg ? 'Changer l\'image' : 'Ajouter une image'),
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
