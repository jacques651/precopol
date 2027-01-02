import 'package:flutter/foundation.dart' show mapEquals, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/account_service.dart';
import '../data/library_service.dart';
import '../models/library.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/library_dialogs.dart';
import '../widgets/page_body.dart';

/// Écrit ou modifie un cours, une fiche, une question, une épreuve ou une
/// annale du formateur. Se ferme avec `true` une fois enregistré.
class LibraryItemFormScreen extends StatefulWidget {
  const LibraryItemFormScreen({
    super.key,
    required this.service,
    required this.library,
    this.item,
    this.sectionId,
    this.folderId,
  });

  final LibraryService service;
  final LibraryContent library;
  final LibraryItem? item;

  /// Place proposée pour un nouveau contenu.
  final String? sectionId;
  final String? folderId;

  @override
  State<LibraryItemFormScreen> createState() => _LibraryItemFormScreenState();
}

class _LibraryItemFormScreenState extends State<LibraryItemFormScreen> {
  static const _maxOptions = 6;

  LibrarySpace get _space => widget.library.space;
  LibraryItem? get _item => widget.item;

  /// Parties du contenu, dans l'ordre de la page : clé, libellé, lignes.
  late final List<(String, String, int)> _parts = switch (_space) {
    LibrarySpace.questions => [
        ('explanation', 'Explication (facultatif)', 3),
      ],
    LibrarySpace.exams => [
        ('subject', 'Matière (facultatif)', 1),
        ('minutes', 'Durée en minutes (120 si vide)', 1),
        ('statement', 'Énoncé', 8),
        ('correction', 'Corrigé (facultatif)', 6),
      ],
    LibrarySpace.papers => [
        ('year', 'Année (facultatif)', 1),
        ('subject', 'Matière (facultatif)', 1),
        ('statement', 'Énoncé (facultatif)', 8),
        ('correction', 'Corrigé (facultatif)', 6),
      ],
    _ => [
        ('text', 'Texte', 10),
        ('source', 'Référence, article de loi (facultatif)', 1),
      ],
  };

  late final _title = TextEditingController(text: _item?.title);
  late final _fields = {
    for (final (key, _, _) in _parts)
      key: TextEditingController(text: _item?.text(key)),
  };
  late final List<TextEditingController> _options = [
    if (_space == LibrarySpace.questions) ...[
      for (final option in _item?.options ?? const <String>[])
        TextEditingController(text: option),
      for (var i = _item?.options.length ?? 0; i < 4; i++)
        TextEditingController(),
    ],
  ];
  late int? _correct = _item?.correct;
  late String _section;
  String? _folder;

  late final Map<String, dynamic> _firstBody;
  late final (String, String, String?) _firstPlace;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final wanted = _item?.sectionId ?? widget.sectionId;
    final known = widget.library.sections.any((s) => s.id == wanted);
    _section = known ? wanted! : widget.library.sections.first.id;
    _folder = known ? _item?.folderId ?? widget.folderId : null;
    _firstBody = _body();
    _firstPlace = (_title.text, _section, _folder);
  }

  @override
  void dispose() {
    for (final field in [_title, ..._fields.values, ..._options]) {
      field.dispose();
    }
    super.dispose();
  }

  /// Réponses écrites, et rang de la bonne parmi elles.
  (List<String>, int?) _answers() {
    final texts = <String>[];
    int? correct;
    for (final (index, field) in _options.indexed) {
      final text = field.text.trim();
      if (text.isEmpty) continue;
      if (index == _correct) correct = texts.length;
      texts.add(text);
    }
    return (texts, correct);
  }

  Map<String, dynamic> _body() {
    final (options, correct) = _answers();
    return {
      for (final MapEntry(:key, :value) in _fields.entries)
        if (value.text.trim().isNotEmpty) key: value.text.trim(),
      if (_space == LibrarySpace.questions) ...{
        'options': options,
        if (correct != null) 'correct': correct,
      },
    };
  }

  bool get _changed {
    final body = _body();
    final options = body.remove('options') as List<String>?;
    final first = {..._firstBody};
    return !listEquals(options, first.remove('options') as List<String>?) ||
        !mapEquals(body, first) ||
        _firstPlace != (_title.text, _section, _folder);
  }

  /// Ce qui manque pour enregistrer, ou null.
  String? _missing() {
    final body = _body();
    if (_title.text.trim().isEmpty) {
      return _space == LibrarySpace.questions
          ? 'Écrivez la question.'
          : 'Donnez un titre.';
    }
    switch (_space) {
      case LibrarySpace.questions:
        if ((body['options'] as List).length < 2) {
          return 'Écrivez au moins deux réponses.';
        }
        if (body['correct'] == null) return 'Cochez la bonne réponse.';
      case LibrarySpace.courses || LibrarySpace.cards:
        if (body['text'] == null) return 'Écrivez le texte.';
      case LibrarySpace.exams:
        if (body['statement'] == null) return 'Écrivez l\'énoncé.';
      case LibrarySpace.papers || LibrarySpace.files:
        break;
    }
    return null;
  }

  Future<void> _save() async {
    String? message = _missing();
    setState(() {
      _error = message;
      _saving = message == null;
    });
    if (message != null) return;
    try {
      await widget.service.saveItem(_space,
          id: _item?.id,
          sectionId: _section,
          folderId: _folder,
          title: _title.text.trim(),
          body: _body());
    } on AccountException catch (error) {
      message = error.message;
    } catch (error, stackTrace) {
      logRecoverableError('library_item_form', error, stackTrace);
      message = 'L\'enregistrement n\'a pas abouti. Réessayez.';
    }
    if (!mounted) return;
    if (message == null) return Navigator.pop(context, true);
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  Future<void> _leave() async {
    if (_saving) return;
    final leave = !_changed ||
        await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Quitter sans enregistrer ?'),
                content: const Text('Ce que vous avez écrit sera perdu.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Quitter')),
                  FilledButton(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46)),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Continuer à écrire')),
                ],
              ),
            ) ==
            true;
    if (leave && mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (left, _) {
          if (!left) _leave();
        },
        child: Scaffold(
          backgroundColor: AppTheme.surface,
          appBar:
              AppBar(title: Text(_item == null ? _space.newLabel : 'Modifier')),
          body: PageBody.narrow(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _title,
                  autofocus: _item == null,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(
                        LibraryService.maxItemTitle),
                  ],
                  decoration: InputDecoration(
                      labelText: _space == LibrarySpace.questions
                          ? 'Question'
                          : 'Titre'),
                ),
                if (_space == LibrarySpace.questions) ..._answerFields(),
                for (final (key, label, lines) in _parts) ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: _fields[key],
                    minLines: lines,
                    maxLines: lines == 1 ? 1 : 24,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: switch (key) {
                      'year' || 'minutes' => TextInputType.number,
                      _ when lines > 1 => TextInputType.multiline,
                      _ => null,
                    },
                    inputFormatters: [
                      if (key == 'year' || key == 'minutes') ...[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(key == 'year' ? 4 : 3),
                      ],
                    ],
                    decoration: InputDecoration(
                        labelText: label, alignLabelWithHint: lines > 1),
                  ),
                ],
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
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                      liveRegion: true,
                      child: Text(_error!,
                          style: TextStyle(color: AppTheme.danger))),
                ],
                if (_saving) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 18),
                FilledButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('Enregistrer')),
              ],
            ),
          ),
        ),
      );

  List<Widget> _answerFields() => [
        const SizedBox(height: 18),
        Text('Réponses proposées · cochez la bonne',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.muted)),
        const SizedBox(height: 6),
        for (final (index, field) in _options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'La bonne réponse est la réponse ${index + 1}',
                  isSelected: _correct == index,
                  onPressed: () => setState(() => _correct = index),
                  icon: Icon(
                      _correct == index
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: _correct == index
                          ? AppTheme.success
                          : AppTheme.muted),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: field,
                    minLines: 1,
                    maxLines: 3,
                    decoration:
                        InputDecoration(labelText: 'Réponse ${index + 1}'),
                  ),
                ),
              ],
            ),
          ),
        if (_options.length < _maxOptions)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: () =>
                    setState(() => _options.add(TextEditingController())),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ajouter une réponse')),
          ),
      ];
}
