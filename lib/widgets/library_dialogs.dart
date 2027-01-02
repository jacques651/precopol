import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/library_service.dart';
import '../models/library.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';

String fileSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} Ko'
    : '${(bytes / 1048576).toStringAsFixed(1).replaceAll('.', ',')} Mo';

/// Fait l'action dans la fenêtre : en cas d'erreur, rien de ce qui a été saisi
/// n'est perdu. Se ferme avec `true` quand elle a réussi.
mixin _Saving<T extends StatefulWidget> on State<T> {
  bool saving = false;
  String? error;

  Future<void> save(Future<void> Function() action) async {
    setState(() {
      saving = true;
      error = null;
    });
    String? message;
    try {
      await action();
    } on AccountException catch (failed) {
      message = failed.message;
    } catch (failed, stackTrace) {
      logRecoverableError('library_dialogs', failed, stackTrace);
      message = 'Cette action n\'a pas abouti. Réessayez.';
    }
    if (!mounted) return;
    if (message == null) return Navigator.pop(context, true);
    setState(() {
      saving = false;
      error = message;
    });
  }

  Widget frame({
    required String title,
    required List<Widget> children,
    required String action,
    required VoidCallback? onSave,
    bool danger = false,
  }) =>
      AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...children,
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child:
                        Text(error!, style: TextStyle(color: AppTheme.danger)),
                  ),
                ],
                if (saving) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: const Text('Annuler')),
          if (danger)
            TextButton(
                style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                onPressed: saving ? null : onSave,
                child: Text(action))
          else
            FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                onPressed: saving ? null : onSave,
                child: Text(action)),
        ],
      );
}

/// Demande un nom, ou un court texte.
class NameDialog extends StatefulWidget {
  const NameDialog({
    super.key,
    required this.title,
    required this.save,
    this.label = 'Nom',
    this.initial = '',
    this.action = 'Enregistrer',
  });

  final String title;
  final String label;
  final String initial;
  final String action;
  final Future<void> Function(String text) save;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> with _Saving<NameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() => save(() => widget.save(_text.text.trim()));

  @override
  Widget build(BuildContext context) => frame(
        title: widget.title,
        action: widget.action,
        onSave: _save,
        children: [
          const SizedBox(height: 6),
          TextField(
            controller: _text,
            autofocus: true,
            decoration: InputDecoration(labelText: widget.label),
            onSubmitted: (_) => saving ? null : _save(),
          ),
        ],
      );
}

class ConfirmDialog extends StatefulWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.text,
    required this.action,
    required this.run,
  });

  final String title;
  final String text;
  final String action;
  final Future<void> Function() run;

  @override
  State<ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<ConfirmDialog>
    with _Saving<ConfirmDialog> {
  @override
  Widget build(BuildContext context) => frame(
        title: widget.title,
        action: widget.action,
        danger: true,
        onSave: () => save(widget.run),
        children: [Text(widget.text, style: TextStyle(color: AppTheme.ink))],
      );
}

/// Renomme un dossier, ou le déplace dans une autre rubrique.
class EditFolderDialog extends StatefulWidget {
  const EditFolderDialog({
    super.key,
    required this.service,
    required this.library,
    required this.folder,
  });

  final LibraryService service;
  final LibraryContent library;
  final LibraryFolder folder;

  @override
  State<EditFolderDialog> createState() => _EditFolderDialogState();
}

class _EditFolderDialogState extends State<EditFolderDialog>
    with _Saving<EditFolderDialog> {
  late final _name = TextEditingController(text: widget.folder.name);
  late String _section = widget.folder.sectionId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => frame(
        title: 'Modifier le dossier',
        action: 'Enregistrer',
        onSave: () => save(() => widget.service
            .renameFolder(widget.folder, _name.text, sectionId: _section)),
        children: [
          const SizedBox(height: 6),
          TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nom')),
          const SizedBox(height: 14),
          LibraryPlace(
            library: widget.library,
            sectionId: _section,
            withFolders: false,
            onChanged: (section, _) => setState(() => _section = section),
          ),
        ],
      );
}

/// Choix de la rubrique, puis du dossier s'il y en a.
class LibraryPlace extends StatelessWidget {
  const LibraryPlace({
    super.key,
    required this.library,
    required this.sectionId,
    this.folderId,
    this.withFolders = true,
    required this.onChanged,
  });

  final LibraryContent library;
  final String sectionId;
  final String? folderId;
  final bool withFolders;
  final void Function(String sectionId, String? folderId) onChanged;

  @override
  Widget build(BuildContext context) {
    final folders =
        withFolders ? library.foldersOf(sectionId) : const <LibraryFolder>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: sectionId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Rubrique'),
          items: [
            for (final section in library.sections)
              DropdownMenuItem(value: section.id, child: Text(section.name)),
          ],
          onChanged: (value) => onChanged(value ?? sectionId, null),
        ),
        if (folders.isNotEmpty) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            // Une autre rubrique a d'autres dossiers.
            key: ValueKey(sectionId),
            initialValue: folderId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Dossier'),
            items: [
              const DropdownMenuItem(child: Text('Aucun dossier')),
              for (final folder in folders)
                DropdownMenuItem(value: folder.id, child: Text(folder.name)),
            ],
            onChanged: (value) => onChanged(sectionId, value),
          ),
        ],
      ],
    );
  }
}

/// Ajoute un fichier, ou le propose pour un candidat.
class LibraryFileDialog extends StatefulWidget {
  const LibraryFileDialog({
    super.key,
    required this.service,
    required this.library,
    this.sectionId,
    this.folderId,
  });

  final LibraryService service;
  final LibraryContent library;
  final String? sectionId;
  final String? folderId;

  @override
  State<LibraryFileDialog> createState() => _LibraryFileDialogState();
}

class _LibraryFileDialogState extends State<LibraryFileDialog>
    with _Saving<LibraryFileDialog> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  PlatformFile? _file;
  late String _section;
  String? _folder;

  bool get _proposal => !widget.library.canManage;

  @override
  void initState() {
    super.initState();
    final known = widget.library.sections.any((s) => s.id == widget.sectionId);
    _section = known ? widget.sectionId! : widget.library.sections.first.id;
    _folder = known ? widget.folderId : null;
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: libraryTypes.keys.toList(),
        withData: true);
    final file = result?.files.singleOrNull;
    if (file == null || !mounted) return;
    String? message;
    final bytes = file.bytes;
    if (bytes == null) {
      message = 'Ce fichier n\'a pas pu être lu.';
    } else {
      try {
        widget.service.checkFile(file.name, bytes, proposal: _proposal);
      } on AccountException catch (failed) {
        message = failed.message;
      }
    }
    setState(() {
      error = message;
      _file = message == null ? file : null;
    });
  }

  /// Les limites de taille, en une phrase.
  String get _limits {
    int mo(String extension) =>
        widget.service.maxBytes(extension, proposal: _proposal) ~/ 1048576;
    final (document, audio, video) = (mo('pdf'), mo('mp3'), mo('mp4'));
    return document == audio && audio == video
        ? 'PDF, Word, Excel, image, audio ou vidéo, $document Mo au plus.'
        : 'PDF, Word, Excel ou image : $document Mo au plus. '
            'Audio : $audio Mo. Vidéo : $video Mo.';
  }

  void _send() {
    final file = _file;
    if (file == null) {
      setState(() => error = 'Choisissez d\'abord un fichier.');
      return;
    }
    save(() => widget.service.addFile(
        sectionId: _section,
        folderId: _folder,
        fileName: file.name,
        bytes: file.bytes!,
        title: _title.text,
        message: _message.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final note = TextStyle(fontSize: 13, height: 1.4, color: AppTheme.muted);
    return frame(
      title: _proposal ? 'Proposer un fichier' : 'Importer un fichier',
      action: _proposal ? 'Envoyer' : 'Ajouter',
      onSave: _send,
      children: [
        if (_proposal) ...[
          Text(
              'L\'administrateur examine votre fichier avant de le publier. '
              'N\'envoyez pas de document qui contient de vrais noms.',
              style: note),
          const SizedBox(height: 14),
        ],
        OutlinedButton.icon(
          onPressed: saving ? null : _pick,
          icon: const Icon(Icons.attach_file, size: 19),
          label: Text(
              _file == null
                  ? 'Choisir un fichier'
                  : '${_file!.name} · ${fileSize(_file!.size)}',
              overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(height: 6),
        Text(
            kPublicTest
                ? '$_limits Version de test : il reste sur cet appareil.'
                : _limits,
            style: note),
        const SizedBox(height: 16),
        TextField(
          controller: _title,
          decoration: const InputDecoration(
              labelText: 'Titre (facultatif)',
              hintText: 'Sinon, le nom du fichier'),
        ),
        const SizedBox(height: 14),
        LibraryPlace(
          library: widget.library,
          sectionId: _section,
          folderId: _folder,
          onChanged: (section, folder) => setState(() {
            _section = section;
            _folder = folder;
          }),
        ),
        if (_proposal) ...[
          const SizedBox(height: 14),
          TextField(
            controller: _message,
            decoration:
                const InputDecoration(labelText: 'Message (facultatif)'),
          ),
        ],
      ],
    );
  }
}

/// Renomme ou déplace un fichier, ou choisit la place d'une proposition.
class EditFileDialog extends StatefulWidget {
  const EditFileDialog({
    super.key,
    required this.service,
    required this.library,
    required this.file,
    this.accept = false,
  });

  final LibraryService service;
  final LibraryContent library;
  final LibraryFile file;
  final bool accept;

  @override
  State<EditFileDialog> createState() => _EditFileDialogState();
}

class _EditFileDialogState extends State<EditFileDialog>
    with _Saving<EditFileDialog> {
  late final _title = TextEditingController(text: widget.file.title);
  late String _section = widget.file.sectionId;
  late String? _folder = widget.file.folderId;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (widget.accept) {
      await widget.service
          .acceptFile(widget.file, sectionId: _section, folderId: _folder);
    } else {
      await widget.service.updateFile(widget.file,
          title: _title.text, sectionId: _section, folderId: _folder);
    }
  }

  @override
  Widget build(BuildContext context) => frame(
        title:
            widget.accept ? 'Accepter la proposition' : 'Modifier le fichier',
        action: widget.accept ? 'Publier' : 'Enregistrer',
        onSave: () => save(_save),
        children: [
          const SizedBox(height: 6),
          if (widget.accept)
            Text(
                '« ${widget.file.title} » sera visible par tous les candidats. '
                'L\'avez-vous ouvert ?',
                style: TextStyle(color: AppTheme.ink, height: 1.4))
          else
            TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Titre')),
          const SizedBox(height: 14),
          LibraryPlace(
            library: widget.library,
            sectionId: _section,
            folderId: _folder,
            onChanged: (section, folder) => setState(() {
              _section = section;
              _folder = folder;
            }),
          ),
        ],
      );
}
