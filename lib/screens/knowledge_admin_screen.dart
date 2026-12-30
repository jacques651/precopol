import '../utils/app_logger.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/document_importer.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/knowledge_taxonomy_repository.dart';
import '../models/knowledge_entry.dart';
import '../models/knowledge_taxonomy.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// ===============================================================
/// RUBRIQUES PAR DÉFAUT
/// ===============================================================
///
/// Ces rubriques existent dès la première installation.
///
/// Les rubriques créées par l'administrateur sont enregistrées
/// séparément dans SharedPreferences.
const List<String> kDefaultRubriques = kKnowledgeTaxonomyLeaves;

/// Compatibilité avec le reste du projet si kRubriques est utilisé
/// ailleurs.
const List<String> kRubriques = kDefaultRubriques;

/// Clé utilisée pour sauvegarder les rubriques personnalisées.
const String _kCustomRubriquesKey = 'knowledge_custom_rubriques';

/// ===============================================================
/// ADMINISTRATION DE LA BANQUE DE CONNAISSANCES
/// ===============================================================

class KnowledgeAdminScreen extends StatefulWidget {
  final String? initialRubrique;

  const KnowledgeAdminScreen({
    super.key,
    this.initialRubrique,
  });

  @override
  State<KnowledgeAdminScreen> createState() => _KnowledgeAdminScreenState();
}

class _KnowledgeAdminScreenState extends State<KnowledgeAdminScreen> {
  final KnowledgeRepository _repo = KnowledgeRepository();

  late String _rubrique;

  List<String> _rubriques = [];
  List<KnowledgeEntry> _entries = [];

  bool _loading = true;
  bool _loadingRubriques = true;

  @override
  void initState() {
    super.initState();

    _rubrique = widget.initialRubrique?.trim().isNotEmpty == true
        ? widget.initialRubrique!
        : kDefaultRubriques.first;

    _initialize();
  }

  /// Initialise les rubriques puis charge les données.
  Future<void> _initialize() async {
    await _loadRubriques();

    if (!mounted) return;

    if (!_rubriques.contains(_rubrique)) {
      _rubrique =
          _rubriques.isNotEmpty ? _rubriques.first : kDefaultRubriques.first;
    }

    await _load();
  }

  /// =============================================================
  /// RUBRIQUES
  /// =============================================================

  Future<void> _loadRubriques() async {
    if (mounted) setState(() => _loadingRubriques = true);
    try {
      final rubriques = await KnowledgeTaxonomyRepository().folderIds();
      if (!mounted) return;
      setState(() {
        _rubriques = rubriques;
        if (_rubriques.isNotEmpty && !_rubriques.contains(_rubrique)) {
          _rubrique = _rubriques.first;
        }
        _loadingRubriques = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingRubriques = false);
      _snack('Impossible de charger les dossiers : $error');
    }
  }

  Future<List<String>> _getCustomRubriques() async {
    final prefs = await SharedPreferences.getInstance();

    return prefs.getStringList(_kCustomRubriquesKey) ?? [];
  }

  Future<void> _saveCustomRubriques(List<String> rubriques) async {
    final prefs = await SharedPreferences.getInstance();

    final cleaned = <String>[];

    for (final rubrique in rubriques) {
      final value = rubrique.trim();

      if (value.isEmpty) continue;

      if (!cleaned.contains(value)) {
        cleaned.add(value);
      }
    }

    await prefs.setStringList(
      _kCustomRubriquesKey,
      cleaned,
    );
  }

  Future<void> _createRubrique() async {
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                Icons.create_new_folder_outlined,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Nouvelle rubrique'),
              ),
            ],
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nom de la rubrique',
              hintText: 'Ex. Droit administratif',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.folder_outlined),
            ),
            onSubmitted: (value) {
              final name = value.trim();

              if (name.isNotEmpty) {
                Navigator.pop(dialogContext, name);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () {
                final name = controller.text.trim();

                if (name.isEmpty) return;

                Navigator.pop(dialogContext, name);
              },
              icon: const Icon(Icons.add),
              label: const Text('Créer'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (result == null || result.trim().isEmpty) return;

    final name = result.trim();

    final existing = _rubriques.any(
      (r) => r.toLowerCase() == name.toLowerCase(),
    );

    if (existing) {
      _snack('Cette rubrique existe déjà.');
      return;
    }

    try {
      final custom = await _getCustomRubriques();

      custom.add(name);

      await _saveCustomRubriques(custom);
      await _loadRubriques();

      if (!mounted) return;

      setState(() {
        _rubrique = name;
      });

      await _load();

      if (!mounted) return;

      _snack('Rubrique « $name » créée.');
    } catch (e) {
      if (!mounted) return;

      _snack('Impossible de créer la rubrique : $e');
    }
  }

  Future<void> _renameRubrique(String oldName) async {
    if (kDefaultRubriques.contains(oldName)) {
      _snack(
        'Les rubriques par défaut ne peuvent pas être renommées.',
      );
      return;
    }

    final controller = TextEditingController(text: oldName);

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Modifier la rubrique'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nom',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.edit_outlined),
            ),
            onSubmitted: (value) {
              final name = value.trim();

              if (name.isNotEmpty) {
                Navigator.pop(dialogContext, name);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                final name = controller.text.trim();

                if (name.isEmpty) return;

                Navigator.pop(dialogContext, name);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (result == null || result.trim().isEmpty) return;

    final newName = result.trim();

    if (newName.toLowerCase() == oldName.toLowerCase()) {
      return;
    }

    final exists = _rubriques.any(
      (r) => r.toLowerCase() == newName.toLowerCase(),
    );

    if (exists) {
      _snack('Une rubrique portant ce nom existe déjà.');
      return;
    }

    try {
      final custom = await _getCustomRubriques();

      final index = custom.indexWhere(
        (r) => r.toLowerCase() == oldName.toLowerCase(),
      );

      if (index == -1) {
        _snack('Rubrique introuvable.');
        return;
      }

      custom[index] = newName;

      await _saveCustomRubriques(custom);
      await _loadRubriques();

      if (!mounted) return;

      setState(() {
        _rubrique = newName;
      });

      await _load();

      if (!mounted) return;

      _snack('Rubrique renommée en « $newName ».');
    } catch (e) {
      if (!mounted) return;

      _snack('Impossible de renommer la rubrique : $e');
    }
  }

  Future<void> _deleteRubrique(String rubrique) async {
    if (kDefaultRubriques.contains(rubrique)) {
      _snack(
        'Les rubriques par défaut ne peuvent pas être supprimées.',
      );
      return;
    }

    final entries = await _repo.search(
      rubrique: rubrique,
    );

    if (!mounted) return;

    String message;

    if (entries.isEmpty) {
      message =
          'La rubrique « $rubrique » est vide.\n\nVoulez-vous réellement la supprimer ?';
    } else {
      message =
          'La rubrique « $rubrique » contient ${entries.length} fiche(s).\n\n'
          'La suppression de la rubrique ne supprimera pas automatiquement '
          'les fiches. Elles devront être déplacées ou resteront associées '
          'à cette ancienne rubrique.';
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Supprimer la rubrique ?'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Supprimer'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      final custom = await _getCustomRubriques();

      custom.removeWhere(
        (r) => r.toLowerCase() == rubrique.toLowerCase(),
      );

      await _saveCustomRubriques(custom);
      await _loadRubriques();

      if (!mounted) return;

      setState(() {
        if (_rubriques.isNotEmpty) {
          _rubrique = _rubriques.first;
        }
      });

      await _load();

      if (!mounted) return;

      _snack('Rubrique « $rubrique » supprimée.');
    } catch (e) {
      if (!mounted) return;

      _snack('Impossible de supprimer la rubrique : $e');
    }
  }

  Future<void> _manageRubriques() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => RubriquesManagerScreen(
          rubriques: List<String>.from(_rubriques),
          onCreate: _createRubriqueFromManager,
          onRename: _renameRubrique,
          onDelete: _deleteRubrique,
        ),
      ),
    );

    if (!mounted) return;

    await _loadRubriques();
    await _load();
  }

  Future<void> _createRubriqueFromManager() async {
    await _createRubrique();
  }

  /// =============================================================
  /// DONNÉES
  /// =============================================================

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
    });

    try {
      final entries = await _repo.search(
        rubrique: _rubrique,
      );

      if (!mounted) return;

      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _entries = [];
        _loading = false;
      });

      _snack('Erreur lors du chargement : $e');
    }
  }

  /// =============================================================
  /// FORMULAIRE
  /// =============================================================

  Future<void> _openForm({
    KnowledgeEntry? entry,
    String? title,
    String? content,
    String? filePath,
    String? fileName,
  }) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => KnowledgeFormScreen(
          entry: entry,
          initialRubrique: _rubrique,
          initialTitle: title,
          initialContent: content,
          initialFilePath: filePath,
          initialFileName: fileName,
          rubriques: _rubriques,
        ),
      ),
    );

    if (!mounted) return;

    if (saved == true) {
      await _load();
    }
  }

  /// =============================================================
  /// IMPORT DOCUMENT
  /// =============================================================

  Future<void> _importDocument() async {
    FilePickerResult? res;

    try {
      res = await FilePicker.platform.pickFiles(
        withData: false,
      );
    } catch (e) {
      if (!mounted) return;

      _snack('Sélecteur de fichier indisponible : $e');
      return;
    }

    if (res == null || res.files.isEmpty) return;

    final file = res.files.single;

    final ext = DocumentImporter.extensionOf(
      file.name,
    );

    if (!DocumentImporter.allowedExtensions.contains(ext)) {
      if (!mounted) return;

      _snack(
        'Format .$ext non pris en charge. '
        'Utilisez PDF, DOC, DOCX ou image.',
      );

      return;
    }

    if (file.size > DocumentImporter.maxBytes) {
      if (!mounted) return;

      _snack(
        'Fichier trop volumineux '
        '(${DocumentImporter.humanSize(file.size)}). '
        'Limite : ${DocumentImporter.maxSizeMb} Mo.',
      );

      return;
    }

    final path = file.path;

    if (path == null) {
      if (!mounted) return;

      _snack('Chemin du fichier introuvable.');
      return;
    }

    if (!mounted) return;

    _snack('Enregistrement du document…');

    String saved;

    try {
      saved = await DocumentImporter.saveCopy(
        path,
        file.name,
      );
    } catch (e) {
      if (!mounted) return;

      _snack('Enregistrement impossible : $e');
      return;
    }

    var content = '';

    if (ext == 'pdf') {
      if (file.size <= DocumentImporter.maxExtractBytes) {
        try {
          content = await DocumentImporter.extractPdfText(
            saved,
          );
        } catch (error, stackTrace) {
          logRecoverableError('knowledge_admin_screen', error, stackTrace);
          content = '';
        }

        if (!mounted) return;

        if (content.trim().isEmpty) {
          _snack(
            'Aucun texte extrait. '
            'Le PDF est peut-être scanné. '
            'Le document reste consultable.',
          );
        }
      } else {
        if (!mounted) return;

        _snack(
          'PDF trop volumineux pour la lecture IA '
          '(> ${DocumentImporter.maxExtractMb} Mo). '
          'Il reste consultable.',
        );
      }
    }

    await _openForm(
      title: DocumentImporter.titleFromFileName(
        file.name,
      ),
      content: content,
      filePath: saved,
      fileName: file.name,
    );
  }

  /// =============================================================
  /// DOCUMENTS
  /// =============================================================

  Future<void> _viewFile(KnowledgeEntry entry) async {
    final path = entry.filePath;

    if (path == null || path.isEmpty) return;

    final result = await OpenFilex.open(path);

    if (!mounted) return;

    if (result.type != ResultType.done) {
      _snack(
        'Ouverture impossible : ${result.message}',
      );
    }
  }

  Future<void> _downloadFile(KnowledgeEntry entry) async {
    final path = entry.filePath;

    if (path == null || path.isEmpty) return;

    await Share.shareXFiles(
      [
        XFile(path),
      ],
      text: entry.title,
    );
  }

  /// =============================================================
  /// SUPPRESSION FICHE
  /// =============================================================

  Future<void> _confirmDelete(KnowledgeEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Supprimer la fiche'),
          content: Text(
            'Supprimer « ${entry.title} » ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                false,
              ),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill,
              ),
              onPressed: () => Navigator.pop(
                dialogContext,
                true,
              ),
              child: const Text('Supprimer'),
            ),
          ],
        );
      },
    );

    if (ok != true || entry.id == null) return;

    try {
      await _repo.delete(entry.id!);

      if (!mounted) return;

      await _load();

      if (!mounted) return;

      _snack('Fiche supprimée.');
    } catch (e) {
      if (!mounted) return;

      _snack('Suppression impossible : $e');
    }
  }

  /// =============================================================
  /// MESSAGE
  /// =============================================================

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
        ),
      );
  }

  /// =============================================================
  /// CARTE D'UNE FICHE
  /// =============================================================

  Widget _entryCard(KnowledgeEntry entry) {
    final hasFile = (entry.filePath ?? '').trim().isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          14,
          10,
          8,
          12,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    entry.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Modifier',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.edit_outlined,
                  ),
                  onPressed: () => _openForm(
                    entry: entry,
                  ),
                ),
                IconButton(
                  tooltip: 'Supprimer',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline,
                    color: AppTheme.danger,
                  ),
                  onPressed: () => _confirmDelete(
                    entry,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    entry.rubrique,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (entry.sourceRef != null &&
                entry.sourceRef!.trim().isNotEmpty) ...[
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.source_outlined,
                    size: 15,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      entry.sourceRef!,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hasFile) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(
                    alpha: 0.04,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.insert_drive_file_outlined,
                      size: 19,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        entry.fileName ?? 'Document',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(40),
                      ),
                      icon: const Icon(
                        Icons.visibility_outlined,
                        size: 18,
                      ),
                      label: const Text('Voir'),
                      onPressed: () => _viewFile(entry),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(40),
                      ),
                      icon: const Icon(
                        Icons.share_outlined,
                        size: 18,
                      ),
                      label: const Text('Partager'),
                      onPressed: () => _downloadFile(entry),
                    ),
                  ),
                ],
              ),
            ] else if (entry.content.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                entry.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// =============================================================
  /// BUILD
  /// =============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text(
          'Banque de connaissances',
        ),
        actions: [
          IconButton(
            tooltip: 'Gérer les rubriques',
            icon: const Icon(
              Icons.folder_copy_outlined,
            ),
            onPressed: _loadingRubriques ? null : _manageRubriques,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _rubriques.isEmpty ? null : () => _openForm(),
        icon: const Icon(
          Icons.edit_note,
        ),
        label: const Text(
          'Saisir',
        ),
      ),
      body: PageBody(
          child: Column(
        children: [
          _buildRubriquePanel(),
          const Divider(
            height: 1,
          ),
          Expanded(
            child: _buildEntries(),
          ),
        ],
      )),
    );
  }

  Widget _buildRubriquePanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      color: AppTheme.primary.withValues(
        alpha: 0.04,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Rubrique à approvisionner',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Gérer les rubriques',
                icon: const Icon(
                  Icons.folder_copy_outlined,
                ),
                onPressed: _loadingRubriques ? null : _manageRubriques,
              ),
              IconButton(
                tooltip: 'Créer une rubrique',
                icon: const Icon(
                  Icons.create_new_folder_outlined,
                ),
                onPressed: _createRubrique,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingRubriques)
            const LinearProgressIndicator()
          else
            DropdownButtonFormField<String>(
              initialValue: _rubriques.contains(_rubrique) ? _rubrique : null,
              isExpanded: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(
                  Icons.folder_open,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
                filled: true,
                fillColor: AppTheme.card,
              ),
              items: _rubriques
                  .map(
                    (rubrique) => DropdownMenuItem<String>(
                      value: rubrique,
                      child: Text(
                        rubrique,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null) return;

                setState(() {
                  _rubrique = value;
                });

                await _load();
              },
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(
                    Icons.upload_file,
                    size: 18,
                  ),
                  label: Text(
                    'Importer dans « $_rubrique »',
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: _rubriques.isEmpty ? null : _importDocument,
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _createRubrique,
                child: const Icon(
                  Icons.add,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Formats : PDF, DOC, DOCX et images. '
            'Chaque document ou fiche est automatiquement '
            'rattaché à la rubrique sélectionnée.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntries() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder_open_outlined,
                size: 54,
                color: AppTheme.muted,
              ),
              const SizedBox(height: 14),
              Text(
                'Aucune fiche dans « $_rubrique ».',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Importez un document ou appuyez sur « Saisir » '
                'pour ajouter une nouvelle donnée.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _entries.length,
      itemBuilder: (_, index) {
        return _entryCard(
          _entries[index],
        );
      },
    );
  }
}

/// ===============================================================
/// GESTIONNAIRE DES RUBRIQUES
/// ===============================================================

class RubriquesManagerScreen extends StatefulWidget {
  final List<String> rubriques;
  final Future<void> Function() onCreate;
  final Future<void> Function(String rubrique) onRename;
  final Future<void> Function(String rubrique) onDelete;

  const RubriquesManagerScreen({
    super.key,
    required this.rubriques,
    required this.onCreate,
    required this.onRename,
    required this.onDelete,
  });

  @override
  State<RubriquesManagerScreen> createState() => _RubriquesManagerScreenState();
}

class _RubriquesManagerScreenState extends State<RubriquesManagerScreen> {
  late List<String> _rubriques;

  @override
  void initState() {
    super.initState();

    _rubriques = List<String>.from(
      widget.rubriques,
    );
  }

  Future<void> _refresh() async {
    if (!mounted) return;

    setState(() {
      _rubriques = List<String>.from(
        widget.rubriques,
      );
    });
  }

  Future<void> _create() async {
    await widget.onCreate();

    if (!mounted) return;

    await _refresh();
  }

  Future<void> _rename(String rubrique) async {
    await widget.onRename(rubrique);

    if (!mounted) return;

    await _refresh();
  }

  Future<void> _delete(String rubrique) async {
    await widget.onDelete(rubrique);

    if (!mounted) return;

    await _refresh();
  }

  bool _isDefault(String rubrique) {
    return kDefaultRubriques.contains(rubrique);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Gestion des rubriques',
        ),
        actions: [
          IconButton(
            tooltip: 'Nouvelle rubrique',
            icon: const Icon(
              Icons.create_new_folder_outlined,
            ),
            onPressed: _create,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(
          Icons.add,
        ),
        label: const Text(
          'Nouvelle rubrique',
        ),
      ),
      body: PageBody(
          child: _rubriques.isEmpty
              ? const Center(
                  child: Text(
                    'Aucune rubrique.',
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    12,
                    12,
                    12,
                    90,
                  ),
                  itemCount: _rubriques.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final rubrique = _rubriques[index];
                    final isDefault = _isDefault(rubrique);

                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.primary.withValues(
                            alpha: 0.08,
                          ),
                          child: Icon(
                            Icons.folder_outlined,
                            color: AppTheme.primary,
                          ),
                        ),
                        title: Text(
                          rubrique,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          isDefault
                              ? 'Rubrique système'
                              : 'Rubrique personnalisée',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            switch (action) {
                              case 'rename':
                                await _rename(rubrique);
                                break;

                              case 'delete':
                                await _delete(rubrique);
                                break;
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem<String>(
                              value: 'rename',
                              enabled: !isDefault,
                              child: const ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  Icons.edit_outlined,
                                ),
                                title: Text(
                                  'Renommer',
                                ),
                              ),
                            ),
                            PopupMenuItem<String>(
                              value: 'delete',
                              enabled: !isDefault,
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  Icons.delete_outline,
                                  color: AppTheme.danger,
                                ),
                                title: const Text(
                                  'Supprimer',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )),
    );
  }
}

/// ===============================================================
/// FORMULAIRE D'AJOUT / MODIFICATION
/// ===============================================================

class KnowledgeFormScreen extends StatefulWidget {
  final KnowledgeEntry? entry;

  final String? initialRubrique;
  final String? initialTitle;
  final String? initialContent;
  final String? initialFilePath;
  final String? initialFileName;

  final List<String>? rubriques;

  const KnowledgeFormScreen({
    super.key,
    this.entry,
    this.initialRubrique,
    this.initialTitle,
    this.initialContent,
    this.initialFilePath,
    this.initialFileName,
    this.rubriques,
  });

  @override
  State<KnowledgeFormScreen> createState() => _KnowledgeFormScreenState();
}

class _KnowledgeFormScreenState extends State<KnowledgeFormScreen> {
  final KnowledgeRepository _repo = KnowledgeRepository();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late String _rubrique;

  late final TextEditingController _title;
  late final TextEditingController _content;
  late final TextEditingController _source;

  String? _filePath;
  String? _fileName;

  bool _saving = false;

  List<String> get _rubriques {
    final values = <String>[
      ...kDefaultRubriques,
      ...(widget.rubriques ?? const <String>[]),
    ];

    final result = <String>[];

    for (final value in values) {
      final rubrique = value.trim();

      if (rubrique.isEmpty) continue;

      if (!result.contains(rubrique)) {
        result.add(rubrique);
      }
    }

    return result;
  }

  @override
  void initState() {
    super.initState();

    final entry = widget.entry;

    _rubrique =
        entry?.rubrique ?? widget.initialRubrique ?? kDefaultRubriques.first;

    if (!_rubriques.contains(_rubrique)) {
      _rubrique = _rubriques.first;
    }

    _title = TextEditingController(
      text: entry?.title ?? widget.initialTitle ?? '',
    );

    _content = TextEditingController(
      text: entry?.content ?? widget.initialContent ?? '',
    );

    _source = TextEditingController(
      text: entry?.sourceRef ?? '',
    );

    _filePath = entry?.filePath ?? widget.initialFilePath;

    _fileName = entry?.fileName ?? widget.initialFileName;
  }

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _source.dispose();

    super.dispose();
  }

  /// =============================================================
  /// SAUVEGARDE
  /// =============================================================

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!mounted) return;

    setState(() {
      _saving = true;
    });

    try {
      final entry = KnowledgeEntry(
        id: widget.entry?.id,
        rubrique: _rubrique,
        title: _title.text.trim(),
        content: _content.text.trim(),
        sourceRef: _source.text.trim().isEmpty ? null : _source.text.trim(),
        filePath: _filePath,
        fileName: _fileName,
      );

      if (entry.id == null) {
        await _repo.add(entry);
      } else {
        await _repo.update(entry);
      }

      if (!mounted) return;

      Navigator.pop(
        context,
        true,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _saving = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Enregistrement impossible : $e',
          ),
        ),
      );
    }
  }

  /// =============================================================
  /// EXTRACTION PDF
  /// =============================================================

  Future<void> _extractPdfText() async {
    final path = _filePath;

    if (path == null || path.isEmpty) return;

    try {
      final text = await DocumentImporter.extractPdfText(
        path,
      );

      if (!mounted) return;

      if (text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Aucun texte extrait. '
              'Le PDF est peut-être scanné.',
            ),
          ),
        );

        return;
      }

      setState(() {
        _content.text = text;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Texte extrait dans le champ Contenu.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Extraction impossible : $e',
          ),
        ),
      );
    }
  }

  /// =============================================================
  /// BUILD FORMULAIRE
  /// =============================================================

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.entry != null;

    final hasPdf = (_filePath ?? '').toLowerCase().endsWith('.pdf');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEdit ? 'Modifier une fiche' : 'Nouvelle fiche',
        ),
      ),
      body: PageBody(
          child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            /// RUBRIQUE
            DropdownButtonFormField<String>(
              initialValue: _rubrique,
              decoration: const InputDecoration(
                labelText: 'Rubrique',
                border: OutlineInputBorder(),
                prefixIcon: Icon(
                  Icons.folder_outlined,
                ),
              ),
              items: _rubriques
                  .map(
                    (rubrique) => DropdownMenuItem<String>(
                      value: rubrique,
                      child: Text(
                        rubrique,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;

                setState(() {
                  _rubrique = value;
                });
              },
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Rubrique requise';
                }

                return null;
              },
            ),

            const SizedBox(height: 14),

            /// TITRE
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Titre',
                border: OutlineInputBorder(),
                prefixIcon: Icon(
                  Icons.title,
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Titre requis';
                }

                return null;
              },
            ),

            const SizedBox(height: 14),

            /// CONTENU
            TextFormField(
              controller: _content,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes / contenu / description',
                hintText: 'Saisissez ici les informations...',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
                prefixIcon: Padding(
                  padding: EdgeInsets.only(
                    bottom: 90,
                  ),
                  child: Icon(
                    Icons.description_outlined,
                  ),
                ),
              ),
              minLines: 6,
              maxLines: 20,
            ),

            /// DOCUMENT
            if (_fileName != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(
                    alpha: 0.08,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.accent.withValues(
                      alpha: 0.25,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.attach_file,
                      size: 19,
                      color: AppTheme.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Document joint : $_fileName',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            /// EXTRACTION PDF
            if (hasPdf) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(
                  Icons.text_snippet_outlined,
                  size: 18,
                ),
                label: const Text(
                  'Extraire le texte du PDF pour l’IA',
                ),
                onPressed: _extractPdfText,
              ),
            ],

            const SizedBox(height: 14),

            /// SOURCE
            TextFormField(
              controller: _source,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Source / référence (facultatif)',
                hintText: 'Ex. Code pénal, loi n°..., annale...',
                border: OutlineInputBorder(),
                prefixIcon: Icon(
                  Icons.source_outlined,
                ),
              ),
            ),

            const SizedBox(height: 20),

            /// ENREGISTRER
            FilledButton.icon(
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.onFill,
                      ),
                    )
                  : const Icon(
                      Icons.save_outlined,
                    ),
              label: Text(
                _saving ? 'Enregistrement…' : 'Enregistrer',
              ),
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      )),
    );
  }
}
