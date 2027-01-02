import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'library_item_form_screen.dart';
import 'library_item_screen.dart';
import 'premium_screen.dart';
import 'quiz_screen.dart';
import '../widgets/premium_gate.dart';
import '../data/account_service.dart';
import '../data/file_output.dart';
import '../data/library_service.dart';
import '../models/enums.dart';
import '../models/library.dart';
import '../navigation/app_sections.dart';
import '../navigation/library_fact.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/card_rows.dart';
import '../widgets/exam_date.dart';
import '../widgets/library_dialogs.dart';
import '../widgets/page_body.dart';
import '../widgets/pill_tabs.dart';
import '../widgets/study_widgets.dart';

enum _View { common, trainers, proposals }

/// Médiathèque : des rubriques, leurs dossiers et leurs fichiers.
///
/// Le candidat consulte la commune et celles de ses formateurs. Le formateur
/// gère la sienne, l'administrateur gère la commune.
///
/// Les autres espaces marchent de même pour les cours, fiches, questions,
/// épreuves et annales d'un formateur, lus par ses candidats.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen(
      {super.key, this.service, this.space = LibrarySpace.files, this.common});

  final LibrarySpace space;

  /// Page des contenus communs de même sorte, ouverte en lecture.
  final WidgetBuilder? common;

  /// Remplacé dans les essais.
  final LibraryService? service;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late final _service = widget.service ?? LibraryService.instance!;
  final _query = TextEditingController();

  Libraries? _libraries;
  bool _failed = false;
  String? _error;
  late var _view =
      _inSpace && _role == UserRole.candidat ? _View.trainers : _View.common;

  /// Rubrique et dossier ouverts.
  String? _sectionId;
  String? _folderId;

  /// Fichier en cours d'ouverture ou de téléchargement.
  String? _busy;

  late final UserRole _role = switch (context.read<AppState>()) {
    final state when state.isAdmin => UserRole.admin,
    final state when state.isFormateur => UserRole.formateur,
    _ => UserRole.candidat,
  };

  LibrarySpace get _space => widget.space;
  bool get _inSpace => _space != LibrarySpace.files;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final libraries = await _service.load(_space);
      if (!mounted) return;
      if (!_inSpace) showLibraryFact(_role, libraries);
      setState(() {
        _libraries = libraries;
        _failed = false;
        // Rien à revenir voir si la rubrique a disparu entre-temps.
        if (_openSection == null) _sectionId = _folderId = null;
        if (_openFolder == null) _folderId = null;
      });
    } catch (error, stackTrace) {
      logRecoverableError('library_screen', error, stackTrace);
      if (!mounted) return;
      setState(() {
        _failed = true;
        _error = error is AccountException ? error.message : null;
      });
    }
  }

  /// La médiathèque que la personne gère, ou la commune pour un candidat.
  LibraryContent get _own => _role == UserRole.formateur
      ? _libraries!.mine ?? _libraries!.common
      : _libraries!.common;

  List<LibraryContent> get _shown =>
      _view == _View.trainers ? _libraries!.trainers : [_own];

  (LibraryContent, LibrarySection)? get _openSection {
    for (final library in _libraries == null ? const [] : _shown) {
      for (final section in library.sections) {
        if (section.id == _sectionId) return (library, section);
      }
    }
    return null;
  }

  LibraryFolder? get _openFolder => _openSection?.$1.folders
      .where((folder) => folder.id == _folderId)
      .firstOrNull;

  void _go({String? section, String? folder}) => setState(() {
        _sectionId = section;
        _folderId = folder;
      });

  void _say(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _output(
      LibraryFile file, Future<String?> Function(LibraryFile) action) async {
    if (_busy != null) return;
    setState(() => _busy = file.id);
    String? message;
    try {
      message = await action(file);
    } on AccountException catch (error) {
      message = error.message;
    } catch (error, stackTrace) {
      logRecoverableError('library_screen', error, stackTrace);
      message = 'Ce fichier n\'a pas pu être ouvert. Réessayez.';
    }
    if (!mounted) return;
    setState(() => _busy = null);
    _say(message);
  }

  /// Montre une fenêtre, puis relit la médiathèque si elle a changé.
  Future<void> _ask(Widget dialog, [String? done]) async {
    final changed =
        await showDialog<bool>(context: context, builder: (_) => dialog);
    if (changed != true || !mounted) return;
    await _load();
    _say(done);
  }

  void _addFile() => _ask(
      LibraryFileDialog(
          service: _service,
          library: _own,
          sectionId: _sectionId,
          folderId: _folderId),
      _own.canManage
          ? 'Le fichier est ajouté.'
          : 'Merci. L\'administrateur va examiner votre proposition.');

  void _addSection() => _ask(NameDialog(
      title: 'Nouvelle rubrique',
      action: 'Créer',
      save: (name) => _service.addSection(_own, name)));

  void _renameSection(LibrarySection section) => _ask(NameDialog(
      title: 'Renommer la rubrique',
      initial: section.name,
      save: (name) => _service.renameSection(section, name)));

  void _deleteSection(LibrarySection section) => _ask(ConfirmDialog(
      title: 'Supprimer la rubrique',
      text: '« ${section.name} » sera supprimée. Elle doit être vide.',
      action: 'Supprimer',
      run: () => _service.deleteSection(section)));

  Future<void> _editFolder(LibraryFolder folder) async {
    await _ask(
        EditFolderDialog(service: _service, library: _own, folder: folder));
    // Un dossier déplacé reste ouvert, dans sa nouvelle rubrique.
    for (final item in _own.folders) {
      if (mounted && item.id == folder.id && item.sectionId != _sectionId) {
        _go(section: item.sectionId, folder: item.id);
      }
    }
  }

  void _deleteFolder(LibraryFolder folder) => _ask(ConfirmDialog(
      title: 'Supprimer le dossier',
      text: '« ${folder.name} » sera supprimé. Il doit être vide.',
      action: 'Supprimer',
      run: () => _service.deleteFolder(folder)));

  void _deleteFile(LibraryFile file) => _ask(
      ConfirmDialog(
          title: 'Supprimer le fichier',
          text: '« ${file.title} » sera supprimé définitivement. '
              'Les candidats ne le verront plus.',
          action: 'Supprimer',
          run: () => _service.deleteFile(file)),
      'Le fichier est supprimé.');

  Future<void> _write([LibraryItem? item]) async {
    final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => LibraryItemFormScreen(
                service: _service,
                library: _own,
                item: item,
                sectionId: _sectionId,
                folderId: _folderId)));
    if (saved != true || !mounted) return;
    await _load();
    _say(item == null
        ? 'C\'est enregistré. Vos candidats peuvent le lire.'
        : 'Les changements sont enregistrés.');
  }

  void _deleteItem(LibraryItem item) => _ask(
      ConfirmDialog(
          title: 'Supprimer',
          text: '« ${item.title} » sera supprimé définitivement. '
              'Vos candidats ne le verront plus.',
          action: 'Supprimer',
          run: () => _service.deleteItem(item)),
      'C\'est supprimé.');

  void _openItem(LibraryContent library, LibraryItem item) {
    if (_space == LibrarySpace.questions && !library.canManage) {
      return _quiz(library, [item], item.title);
    }
    Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) => LibraryItemScreen(
                space: _space,
                item: item,
                place: _place(library, item.sectionId, item.folderId),
                // Le candidat compose avant de lire le corrigé.
                timed: !library.canManage)));
  }

  void _quiz(LibraryContent library, List<LibraryItem> items, String title) {
    final questions = quizOf(items);
    if (questions.isEmpty) return;
    Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                QuizScreen.given(questions: questions, heading: title)));
  }

  Future<void> _addStartSections() async {
    try {
      await _service.addStartSections(_own);
      await _load();
    } on AccountException catch (error) {
      _say(error.message);
    }
  }

  // ------------------------------------------------------------ Affichage

  @override
  Widget build(BuildContext context) => PopScope(
        // Le bouton de retour remonte d'abord au dossier, puis à la rubrique.
        canPop: _sectionId == null,
        onPopInvokedWithResult: (left, _) {
          if (!left) _up();
        },
        child: Scaffold(
          appBar: AppBar(
              title: Text(switch (_role) {
            UserRole.candidat when _inSpace =>
              '${_space.label} de votre formateur',
            UserRole.formateur when _inSpace => 'Mes ${_space.plural}',
            UserRole.candidat => 'Médiathèque',
            UserRole.formateur => 'Ma médiathèque',
            UserRole.admin => 'Médiathèque des candidats',
          })),
          body: PageBody(
            maxWidth: 1240,
            child: _libraries == null && !_failed
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                      children: _libraries == null
                          ? [
                              if (_error != null) ...[
                                Text(_error!,
                                    style: TextStyle(color: AppTheme.ink)),
                                const SizedBox(height: 12),
                              ],
                              LoadError(onRetry: _load),
                            ]
                          : _content(_libraries!),
                    ),
                  ),
          ),
        ),
      );

  void _up() => _go(section: _folderId == null ? null : _sectionId);

  List<Widget> _content(Libraries libraries) {
    final searching = _query.text.trim().isNotEmpty;
    final open = _openSection;
    return [
      if (_role == UserRole.formateur) ...[
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
                _inSpace
                    ? 'Seuls vos candidats acceptés voient cette page.'
                    : 'Seuls vos candidats voient ces fichiers.',
                style: TextStyle(color: AppTheme.muted)),
            if (widget.common case final common?)
              TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => Navigator.push<void>(
                      context, MaterialPageRoute(builder: common)),
                  child: Text('Voir les ${_space.plural} '
                      '${_space == LibrarySpace.courses ? 'communs' : 'communes'}')),
          ],
        ),
        const SizedBox(height: 12),
      ],
      _toolbar(libraries),
      const SizedBox(height: 16),
      if (libraries.offline) ...[
        Text('Hors ligne : voici la dernière liste connue.',
            style: TextStyle(color: AppTheme.warning)),
        const SizedBox(height: 12),
      ],
      if (_busy != null) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 12),
      ],
      if (searching)
        ..._results(libraries)
      else if (_view == _View.proposals)
        ..._proposals()
      else if (open != null)
        ..._section(open.$1, open.$2)
      else if (_view == _View.trainers)
        ..._trainers(libraries.trainers)
      else
        ..._sections(_own),
    ];
  }

  Widget _toolbar(Libraries libraries) {
    final common = libraries.common;
    final waiting = _role == UserRole.admin
        ? common.proposals.length
        : common.myProposals.length;
    // Trois noms courts tiennent sur une ligne de téléphone.
    final short = waiting > 0 && MediaQuery.sizeOf(context).width < 600;
    final tabs = <(_View, String)>[
      // Les contenus communs ont déjà leur page.
      if (_role == UserRole.candidat && !_inSpace) ...[
        (_View.common, short ? 'Communs' : 'Textes communs'),
        (_View.trainers, short ? 'Formateur' : 'De mon formateur'),
        if (waiting > 0)
          (_View.proposals, short ? 'Propositions' : 'Mes propositions'),
      ] else if (_role == UserRole.admin) ...[
        (_View.common, 'Rubriques'),
        (
          _View.proposals,
          waiting == 0 ? 'Propositions' : 'Propositions · $waiting'
        ),
      ],
    ];
    final pills = tabs.isEmpty
        ? null
        : PillTabs(
            labels: [for (final tab in tabs) tab.$2],
            index: tabs.indexWhere((tab) => tab.$1 == _view),
            onSelected: (i) => setState(() {
              _view = tabs[i].$1;
              _sectionId = _folderId = null;
              _query.clear();
            }),
          );
    final search = TextField(
      controller: _query,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: _inSpace ? 'Rechercher par titre' : 'Rechercher un texte',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _query.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Effacer',
                onPressed: () => setState(_query.clear),
                icon: const Icon(Icons.close)),
      ),
    );
    final buttons = _buttons();
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 900) {
        return Row(children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: pills)),
          const SizedBox(width: 16),
          SizedBox(width: 270, child: search),
          for (final button in buttons) ...[const SizedBox(width: 10), button],
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pills != null) ...[pills, const SizedBox(height: 12)],
          search,
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 10, runSpacing: 10, children: buttons),
          ],
        ],
      );
    });
  }

  static const _small = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, 46)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
  );

  List<Widget> _buttons() {
    final library = _own;
    final section = _openSection?.$2;
    if (library.canPropose) {
      return [
        if (_view != _View.trainers && library.sections.isNotEmpty)
          OutlinedButton.icon(
              style: _small,
              onPressed: _addFile,
              icon: const Icon(Icons.upload_outlined, size: 18),
              label: const Text('Proposer un fichier')),
      ];
    }
    if (!library.canManage || _view == _View.proposals) return const [];
    return [
      if (section == null)
        OutlinedButton.icon(
            style: _small,
            onPressed: _addSection,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Nouvelle rubrique'))
      else if (_folderId == null)
        OutlinedButton.icon(
            style: _small,
            onPressed: () => _ask(NameDialog(
                title: 'Nouveau dossier',
                action: 'Créer',
                save: (name) => _service.addFolder(section.id, name))),
            icon: const Icon(Icons.create_new_folder_outlined, size: 18),
            label: const Text('Nouveau dossier')),
      if (library.sections.isNotEmpty) ...[
        if (_inSpace && _space.takesFiles)
          OutlinedButton.icon(
              style: _small,
              onPressed: _addFile,
              icon: const Icon(Icons.upload_outlined, size: 18),
              label: const Text('Importer'))
        else if (!_inSpace)
          FilledButton.icon(
              style: _small,
              onPressed: _addFile,
              icon: const Icon(Icons.upload_outlined, size: 18),
              label: const Text('Importer')),
        if (_inSpace)
          FilledButton.icon(
              style: _small,
              onPressed: _write,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(_space.newLabel)),
      ],
    ];
  }

  Widget _empty(String text, [Widget? action]) => StudyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TextStyle(color: AppTheme.ink, height: 1.4)),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      );

  static String _count(int n, String word) => '$n $word${n > 1 ? 's' : ''}';

  List<Widget> _sections(LibraryContent library) => [
        if (library.sections.isEmpty)
          _empty(
              library.canManage && _inSpace
                  ? 'Rien ici pour le moment. Commencez avec les matières du '
                      'concours (droit pénal, procédure pénale…) ou créez vos '
                      'propres rubriques.'
                  : library.canManage
                      ? 'Votre médiathèque est vide. Commencez avec les rubriques '
                          'habituelles (lois, décrets, modules…) ou créez les '
                          'vôtres.'
                      : 'Aucun texte pour le moment.',
              library.canManage
                  ? FilledButton(
                      style: _small,
                      onPressed: _addStartSections,
                      child: Text(_inSpace
                          ? 'Créer les matières du concours'
                          : 'Créer les rubriques habituelles'))
                  : null)
        else
          LayoutBuilder(
            builder: (context, constraints) => CardRows(
              columns: constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 600
                      ? 3
                      : 2,
              children: [
                for (final section in library.sections)
                  _sectionCard(library, section),
              ],
            ),
          ),
      ];

  Widget _sectionCard(LibraryContent library, LibrarySection section) {
    final count = library.countsOf(section.id);
    final folders = library.foldersOf(section.id).map((f) => f.name);
    final muted = TextStyle(fontSize: 13, color: AppTheme.muted);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Semantics(
          button: true,
          child: InkWell(
            onTap: () => _go(section: section.id),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 12, library.canManage ? 4 : 12,
                  library.canManage ? 4 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(section.name,
                            style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.ink)),
                      ),
                      if (!library.canManage)
                        Icon(Icons.chevron_right,
                            size: 20, color: AppTheme.muted),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                            [
                              if (count.folders > 0)
                                _count(count.folders, 'dossier'),
                              count.contents == 0
                                  ? 'Vide'
                                  : _space.count(count.contents),
                            ].join(' · '),
                            style: muted),
                      ),
                      if (library.canManage)
                        ..._edit(section.name,
                            rename: () => _renameSection(section),
                            delete: () => _deleteSection(section)),
                    ],
                  ),
                  if (folders.isNotEmpty)
                    Text(folders.join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted.copyWith(color: AppTheme.accent)),
                ],
              ),
            ),
          )),
    );
  }

  List<Widget> _edit(String name,
          {required VoidCallback rename, required VoidCallback delete}) =>
      [
        IconButton(
            tooltip: 'Modifier « $name »',
            visualDensity: VisualDensity.compact,
            onPressed: rename,
            icon: Icon(Icons.edit_outlined, size: 19, color: AppTheme.muted)),
        IconButton(
            tooltip: 'Supprimer « $name »',
            visualDensity: VisualDensity.compact,
            onPressed: delete,
            icon: Icon(Icons.delete_outline, size: 19, color: AppTheme.danger)),
      ];

  List<Widget> _trainers(List<LibraryContent> trainers) => [
        if (trainers.every((library) => library.sections.isEmpty))
          _empty(
              _inSpace
                  ? 'Les ${_space.plural} de votre formateur s\'affichent ici '
                      'dès qu\'il vous a accepté et qu\'il en a ajouté.'
                  : 'Les textes de votre formateur s\'affichent ici dès qu\'il '
                      'vous a accepté et qu\'il en a ajouté.',
              OutlinedButton(
                  style: _small,
                  onPressed: () => openMenu(_role, 'formations'),
                  child: const Text('Voir les formateurs')))
        else
          for (final library in trainers)
            if (library.sections.isNotEmpty) ...[
              CardTitle((library.trainerName ?? '').isEmpty
                  ? 'Votre formateur'
                  : library.trainerName!),
              const SizedBox(height: 10),
              ..._sections(library),
              const SizedBox(height: 20),
            ],
      ];

  List<Widget> _section(LibraryContent library, LibrarySection section) {
    final folder = _openFolder;
    final folders = folder == null
        ? library.foldersOf(section.id)
        : const <LibraryFolder>[];
    final files = library.filesIn(section.id, folderId: folder?.id);
    final items = library.itemsIn(section.id, folderId: folder?.id);
    // Le quiz d'une rubrique comprend les questions de ses dossiers.
    final asked = _space != LibrarySpace.questions
        ? const <LibraryItem>[]
        : folder != null
            ? items
            : library.items.where((i) => i.sectionId == section.id).toList();
    return [
      Row(
        children: [
          IconButton(
              tooltip: 'Revenir',
              onPressed: _up,
              icon: Icon(Icons.arrow_back, color: AppTheme.accent)),
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                  folder == null
                      ? section.name
                      : '${section.name} · ${folder.name}',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink)),
            ),
          ),
          if (folder != null && library.canManage)
            ..._edit(folder.name,
                rename: () => _editFolder(folder),
                delete: () => _deleteFolder(folder)),
        ],
      ),
      const SizedBox(height: 10),
      if (asked.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
              style: _small,
              onPressed: () =>
                  _quiz(library, asked, folder?.name ?? section.name),
              icon: const Icon(Icons.play_arrow, size: 20),
              label: Text(library.canManage
                  ? 'Essayer le quiz'
                  : 'Commencer le quiz · ${_space.count(asked.length)}')),
        ),
        const SizedBox(height: 14),
      ],
      if (folders.isNotEmpty) ...[
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in folders)
              OutlinedButton.icon(
                style: _small,
                onPressed: () => _go(section: section.id, folder: item.id),
                icon: const Icon(Icons.folder_outlined, size: 19),
                label: Text('${item.name} · ${library.countInFolder(item.id)}'),
              ),
          ],
        ),
        const SizedBox(height: 14),
      ],
      if (files.isEmpty && items.isEmpty && folders.isEmpty)
        _empty(library.canManage && _inSpace
            ? 'Rien ici. Utilisez « ${_space.newLabel} » pour commencer.'
            : _inSpace
                ? 'Rien ici pour le moment.'
                : library.canManage
                    ? 'Aucun fichier ici. Utilisez « Importer » pour en ajouter.'
                    : 'Aucun fichier ici pour le moment.')
      else if (files.isNotEmpty || items.isNotEmpty)
        _list([
          for (final item in items) _itemRow(library, item),
          for (final file in files) _row(library, file),
        ]),
    ];
  }

  Widget _itemRow(LibraryContent library, LibraryItem item, {String? place}) {
    final details = [
      if (place != null) place,
      if (item.text('year').isNotEmpty) item.text('year'),
      if (item.text('subject').isNotEmpty) item.text('subject'),
      if (_space == LibrarySpace.exams) '${examMinutes(item)} min',
      if (_space == LibrarySpace.questions)
        '${item.options.length} réponses proposées'
      else
        longDate(item.createdAt),
    ];
    return InkWell(
      onTap: () => _openItem(library, item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
        child: Row(
          children: [
            IconTile(_space.icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w600, color: AppTheme.ink)),
                  Text(details.join(' · '),
                      style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                ],
              ),
            ),
            if (library.canManage)
              ..._edit(item.title,
                  rename: () => _write(item), delete: () => _deleteItem(item))
            else
              Icon(Icons.chevron_right, size: 20, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }

  Widget _list(List<Widget> rows) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1),
              row,
            ],
          ],
        ),
      );

  /// Faux pour un fichier Premium sans abonnement.
  bool _isOpen(LibraryFile file) => !file.isPremium || _libraries!.premiumOpen;

  Future<void> _offers() async {
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
    if (mounted) await _load();
  }

  Future<void> _setPremium(LibraryFile file) async {
    try {
      await _service.setPremium(file, premium: !file.isPremium);
      await _load();
      _say(file.isPremium
          ? '« ${file.title} » est gratuit.'
          : '« ${file.title} » est réservé au Premium.');
    } on AccountException catch (error) {
      _say(error.message);
    }
  }

  Widget _row(LibraryContent library, LibraryFile file, {String? place}) =>
      InkWell(
        onTap: () => _isOpen(file) ? _output(file, FileOutput.open) : _offers(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
          child: Row(
            children: [
              _KindBadge(file.kind),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(file.title,
                        style: TextStyle(
                            fontWeight: FontWeight.w600, color: AppTheme.ink)),
                    Text(
                        [
                          if (place != null) place,
                          fileSize(file.sizeBytes),
                          longDate(file.createdAt),
                        ].join(' · '),
                        style: TextStyle(fontSize: 13, color: AppTheme.muted)),
                  ],
                ),
              ),
              if (file.isPremium) const PremiumBadge(),
              if (_isOpen(file))
                IconButton(
                    tooltip: 'Télécharger « ${file.title} »',
                    onPressed: () => _output(file, FileOutput.download),
                    icon: Icon(Icons.download_outlined, color: AppTheme.accent))
              else
                IconButton(
                    tooltip: 'Voir les offres Premium',
                    onPressed: _offers,
                    icon: Icon(Icons.lock_outline, color: AppTheme.muted)),
              if (_role == UserRole.admin && library.canManage)
                IconButton(
                    tooltip: file.isPremium
                        ? 'Rendre « ${file.title} » gratuit'
                        : 'Réserver « ${file.title} » au Premium',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _setPremium(file),
                    icon: Icon(
                        file.isPremium
                            ? Icons.workspace_premium
                            : Icons.workspace_premium_outlined,
                        size: 20,
                        color:
                            file.isPremium ? AppTheme.accent : AppTheme.muted)),
              if (library.canManage)
                ..._edit(file.title,
                    rename: () => _ask(
                        EditFileDialog(
                            service: _service, library: library, file: file),
                        'Le fichier est modifié.'),
                    delete: () => _deleteFile(file)),
            ],
          ),
        ),
      );

  List<Widget> _results(Libraries libraries) {
    // Chacun cherche dans ce que cette page lui montre.
    final found = _role == UserRole.candidat
        ? libraries.search(_query.text)
        : [
            for (final file in _own.search(_query.text))
              (library: _own, file: file),
          ];
    final items = [
      for (final library in _role == UserRole.candidat ? libraries.all : [_own])
        for (final item in library.searchItems(_query.text))
          (library: library, item: item),
    ];
    if (found.isEmpty && items.isEmpty) {
      return [
        _empty(
            '${_inSpace ? 'Rien' : 'Aucun texte'} ne correspond à « ${_query.text.trim()} ».')
      ];
    }
    return [
      Text(_count(found.length + items.length, 'résultat'),
          style: TextStyle(color: AppTheme.muted)),
      const SizedBox(height: 10),
      _list([
        for (final (:library, :item) in items)
          _itemRow(library, item,
              place: _place(library, item.sectionId, item.folderId)),
        for (final (:library, :file) in found)
          _row(library, file,
              place: _place(library, file.sectionId, file.folderId)),
      ]),
    ];
  }

  static String _place(
          LibraryContent library, String sectionId, String? folderId) =>
      [
        if ((library.trainerName ?? '').isNotEmpty) library.trainerName!,
        for (final section in library.sections)
          if (section.id == sectionId) section.name,
        for (final folder in library.folders)
          if (folder.id == folderId) folder.name,
      ].join(' · ');

  List<Widget> _proposals() {
    final library = _own;
    if (!library.canManage) {
      return [
        for (final file in library.myProposals) _myProposal(library, file),
      ];
    }
    final waiting = library.proposals;
    if (waiting.isEmpty) {
      return [_empty('Aucune proposition à examiner.')];
    }
    return [
      Text(
          'Ouvrez chaque fichier avant de l\'accepter : un procès-verbal peut '
          'contenir de vrais noms.',
          style: TextStyle(color: AppTheme.warning, height: 1.4)),
      const SizedBox(height: 12),
      for (final file in waiting) _review(library, file),
    ];
  }

  Widget _proposal(LibraryFile file, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: StudyCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KindBadge(file.kind),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(file.title,
                        style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink)),
                    ...children,
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _review(LibraryContent library, LibraryFile file) => _proposal(file, [
        Text(
            [
              if ((file.proposedBy ?? '').isNotEmpty)
                'Proposé par ${file.proposedBy}',
              _place(library, file.sectionId, file.folderId),
              fileSize(file.sizeBytes),
              longDate(file.createdAt),
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: AppTheme.muted)),
        if (file.message.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(file.message, style: TextStyle(color: AppTheme.ink)),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton(
                style: _small,
                onPressed: () => _output(file, FileOutput.open),
                child: const Text('Ouvrir')),
            FilledButton(
                style: _small,
                onPressed: () => _ask(
                    EditFileDialog(
                        service: _service,
                        library: library,
                        file: file,
                        accept: true),
                    'Le fichier est publié pour les candidats.'),
                child: const Text('Accepter')),
            TextButton(
                style: TextButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    foregroundColor: AppTheme.danger),
                onPressed: () => _ask(
                    NameDialog(
                        title: 'Refuser la proposition',
                        label: 'Raison, visible par le candidat',
                        action: 'Refuser',
                        save: (reason) =>
                            _service.refuseFile(file, reason: reason)),
                    'La proposition est refusée.'),
                child: const Text('Refuser')),
          ],
        ),
      ]);

  Widget _myProposal(LibraryContent library, LibraryFile file) =>
      _proposal(file, [
        Text(
            [
              _place(library, file.sectionId, file.folderId),
              'Envoyé le ${longDate(file.createdAt)}',
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: AppTheme.muted)),
        const SizedBox(height: 6),
        Text(file.status.label,
            style: TextStyle(
                fontWeight: FontWeight.w600,
                color: switch (file.status) {
                  LibraryStatus.pending => AppTheme.warning,
                  LibraryStatus.accepted => AppTheme.success,
                  LibraryStatus.refused => AppTheme.danger,
                })),
        if (file.answer.isNotEmpty)
          Text('Réponse : ${file.answer}',
              style: TextStyle(color: AppTheme.ink)),
      ]);
}

class _KindBadge extends StatelessWidget {
  const _KindBadge(this.kind);

  final LibraryKind kind;

  @override
  Widget build(BuildContext context) => Container(
        width: 46,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.tint,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.border),
        ),
        child: FittedBox(
          child: Text(kind.label.toUpperCase(),
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent)),
        ),
      );
}
