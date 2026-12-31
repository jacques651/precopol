import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../data/account_service.dart';
import '../data/document_importer.dart';
import '../data/sharing_service.dart';
import '../models/training_document.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/study_widgets.dart';

/// Documents d'une session. Le formateur les ajoute, les inscrits les lisent.
class TrainingDocumentsScreen extends StatefulWidget {
  const TrainingDocumentsScreen({
    super.key,
    required this.sessionId,
    required this.sessionName,
    required this.leads,
  });

  final String sessionId;
  final String sessionName;
  final bool leads;

  @override
  State<TrainingDocumentsScreen> createState() =>
      _TrainingDocumentsScreenState();
}

class _TrainingDocumentsScreenState extends State<TrainingDocumentsScreen> {
  List<TrainingDocument> _documents = const [];
  bool _loading = true;
  String? _error;

  /// Envoi ou ouverture en cours : une seule action à la fois.
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? error;
    var documents = _documents;
    try {
      documents =
          await SharingService.instance!.trainingDocuments(widget.sessionId);
    } catch (problem) {
      error = '$problem';
    }
    if (!mounted) return;
    setState(() {
      _documents = documents;
      _error = error;
      _loading = false;
    });
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() => _busy = label);
    try {
      await action();
    } on AccountException catch (error) {
      _say('$error');
    } catch (_) {
      _say('Ce document n\'a pas pu être traité. Réessayez.');
    }
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _open(TrainingDocument document) =>
      _run('Ouverture de « ${document.title} »', () async {
        final bytes =
            await SharingService.instance!.readTrainingDocument(document);
        if (kIsWeb) {
          // Le navigateur enregistre le fichier dans les téléchargements.
          await XFile.fromData(bytes,
                  name: document.fileName, mimeType: document.mimeType)
              .saveTo(document.fileName);
          _say('« ${document.title} » est dans vos téléchargements.');
          return;
        }
        final folder = await getTemporaryDirectory();
        final file =
            File('${folder.path}/${document.id}.${document.extension}');
        await file.writeAsBytes(bytes, flush: true);
        final result = await OpenFilex.open(file.path);
        if (result.type != ResultType.done) {
          _say('Aucune application ne peut ouvrir ce fichier.');
        }
      });

  Future<void> _add() async {
    final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: TrainingDocument.mimeTypes.keys.toList(),
        withData: true);
    final file = result?.files.singleOrNull;
    if (file == null || !mounted) return;
    final extension = DocumentImporter.extensionOf(file.name);
    final bytes = file.bytes;
    if (!TrainingDocument.mimeTypes.containsKey(extension)) {
      return _say('Choisissez un fichier PDF, Word, JPG ou PNG.');
    }
    if (bytes == null) return _say('Ce fichier n\'a pas pu être lu.');
    if (bytes.length > TrainingDocument.maxBytes) {
      return _say('Ce fichier dépasse 10 Mo.');
    }
    final fileTitle = DocumentImporter.titleFromFileName(file.name);
    final details = await showDialog<({String title, DocumentKind kind})>(
        context: context, builder: (_) => _DetailsDialog(title: fileTitle));
    if (details == null || !mounted) return;
    // Un titre laissé vide reprend le nom du fichier.
    final title = details.title.isEmpty ? fileTitle : details.title;
    await _run('Envoi de « $title »', () async {
      await SharingService.instance!.addTrainingDocument(
          TrainingDocument(
              id: const Uuid().v4(),
              sessionId: widget.sessionId,
              title: title.length > 160 ? title.substring(0, 160) : title,
              kind: details.kind,
              extension: extension),
          bytes);
      await _load();
    });
  }

  Future<void> _delete(TrainingDocument document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer le document'),
        content: Text('« ${document.title} » ne sera plus disponible pour les '
            'inscrits.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Supprimer')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run('Suppression', () async {
      await SharingService.instance!.deleteTrainingDocument(document);
      await _load();
    });
  }

  static IconData _icon(DocumentKind kind) => switch (kind) {
        DocumentKind.sujet => Icons.description_outlined,
        DocumentKind.corrige => Icons.fact_check_outlined,
        DocumentKind.support => Icons.menu_book_outlined,
      };

  Widget _tile(TrainingDocument document) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: IconTile(_icon(document.kind)),
            title: Text(document.title),
            subtitle: Text(
                '${document.kind.label} · ${document.extension.toUpperCase()}'),
            onTap: _busy == null ? () => _open(document) : null,
            trailing: widget.leads
                ? IconButton(
                    tooltip: 'Supprimer',
                    onPressed: _busy == null ? () => _delete(document) : null,
                    icon: Icon(Icons.delete_outline, color: AppTheme.danger),
                  )
                : Icon(Icons.download_outlined, color: AppTheme.muted),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Documents')),
        floatingActionButton: widget.leads
            ? FloatingActionButton.extended(
                onPressed: _busy == null && !_loading ? _add : null,
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Ajouter un document'),
              )
            : null,
        body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
                    children: [
                      CardTitle(widget.sessionName),
                      const SizedBox(height: 6),
                      Text(
                          widget.leads
                              ? 'Seuls les inscrits dont l\'accès est ouvert '
                                  'voient ces documents. PDF, Word ou image, '
                                  '10 Mo au plus.'
                              : 'Touchez un document pour l\'ouvrir.',
                          style: TextStyle(color: AppTheme.muted, height: 1.4)),
                      const SizedBox(height: 14),
                      if (_busy != null) ...[
                        Text(_busy!, style: TextStyle(color: AppTheme.muted)),
                        const SizedBox(height: 6),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 14),
                      ],
                      if (_error != null)
                        StudyCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_error!,
                                  style: TextStyle(color: AppTheme.ink)),
                              TextButton(
                                  onPressed: _load,
                                  child: const Text('Réessayer')),
                            ],
                          ),
                        )
                      else if (_documents.isEmpty)
                        Text('Aucun document pour le moment.',
                            style: TextStyle(color: AppTheme.ink)),
                      for (final document in _documents) _tile(document),
                    ],
                  ),
                ),
        ),
      );
}

class _DetailsDialog extends StatefulWidget {
  const _DetailsDialog({required this.title});

  final String title;

  @override
  State<_DetailsDialog> createState() => _DetailsDialogState();
}

class _DetailsDialogState extends State<_DetailsDialog> {
  late final _title = TextEditingController(text: widget.title);
  var _kind = DocumentKind.sujet;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Nouveau document'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _title,
                maxLength: 160,
                decoration: const InputDecoration(labelText: 'Titre')),
            DropdownButtonFormField<DocumentKind>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final kind in DocumentKind.values)
                  DropdownMenuItem(value: kind, child: Text(kind.label)),
              ],
              onChanged: (value) => _kind = value ?? _kind,
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(
                  context, (title: _title.text.trim(), kind: _kind)),
              child: const Text('Envoyer')),
        ],
      );
}
