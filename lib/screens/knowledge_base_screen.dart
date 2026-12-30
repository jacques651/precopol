import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/knowledge_taxonomy_repository.dart';
import '../models/knowledge_entry.dart';
import '../models/knowledge_taxonomy.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'knowledge_structure_admin_screen.dart';
import 'knowledge_entry_detail_screen.dart';

/// Banque documentaire PRECO-PN, organisée par pôles et dossiers métier.
class KnowledgeBaseScreen extends StatefulWidget {
  const KnowledgeBaseScreen({super.key});

  @override
  State<KnowledgeBaseScreen> createState() => _KnowledgeBaseScreenState();
}

class _KnowledgeBaseScreenState extends State<KnowledgeBaseScreen> {
  static const _sectionColors = <Color>[
    AppTheme.navy,
    AppTheme.success,
    AppTheme.indigo,
    AppTheme.coral,
    AppTheme.accent,
    AppTheme.plum,
  ];
  static const _sectionIcons = <IconData>[
    Icons.account_balance_outlined,
    Icons.shield_outlined,
    Icons.gavel_outlined,
    Icons.balance_outlined,
    Icons.local_police_outlined,
    Icons.description_outlined,
  ];

  final _repository = KnowledgeRepository();
  final _taxonomyRepository = KnowledgeTaxonomyRepository();
  final _searchController = TextEditingController();
  List<KnowledgeEntry> _entries = const <KnowledgeEntry>[];
  List<KnowledgeSection> _sections = const <KnowledgeSection>[];
  String _query = '';
  String? _selectedSection;
  String? _selectedFolder;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final values = await Future.wait<Object>([
      _repository.search(),
      _taxonomyRepository.getAll(),
    ]);
    final entries = values[0] as List<KnowledgeEntry>;
    final sections = values[1] as List<KnowledgeSection>;
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _sections = sections;
      _loading = false;
    });
  }

  KnowledgeSection? get _currentSection => _sections
      .cast<KnowledgeSection?>()
      .firstWhere((section) => section?.name == _selectedSection,
          orElse: () => null);

  List<KnowledgeEntry> get _visibleEntries {
    final query = _query.trim().toLowerCase();
    return _entries.where((entry) {
      final matchesFolder =
          _selectedFolder == null || entry.rubrique == _selectedFolder;
      final matchesSearch = query.isEmpty ||
          entry.title.toLowerCase().contains(query) ||
          entry.content.toLowerCase().contains(query) ||
          entry.rubrique.toLowerCase().contains(query);
      return matchesFolder && matchesSearch;
    }).toList();
  }

  int _count(String folderId) =>
      _entries.where((entry) => entry.rubrique == folderId).length;

  @override
  Widget build(BuildContext context) {
    final showResults = _selectedFolder != null || _query.trim().isNotEmpty;
    final isAdmin = context.watch<AppState>().isAdmin;
    final section = _currentSection;
    return Scaffold(
      appBar: AppBar(
        leading: section == null
            ? null
            : IconButton(
                tooltip: 'Toutes les catégories',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _selectedSection = null),
              ),
        title: Text(showResults
            ? _folderTitle(_selectedFolder)
            : section?.name ?? 'Banque de données'),
        actions: <Widget>[
          if (isAdmin)
            IconButton(
              tooltip: 'Administration',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const KnowledgeStructureAdminScreen(),
                  ),
                );
                await _load();
              },
            ),
        ],
      ),
      backgroundColor: AppTheme.surface,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      hintText: 'Rechercher un texte, un code, un thème...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: showResults
                      ? _results()
                      : (section == null
                          ? _sectionGrid()
                          : _folderGrid(section)),
                ),
              ],
            ),
    );
  }

  Widget _sectionGrid() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: <Widget>[
          const Text(
            'Explorer la documentation',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.navy),
          ),
          const SizedBox(height: 6),
          Text(
            '${_entries.length} document(s) classé(s) dans les pôles métier.',
            style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.67)),
          ),
          const SizedBox(height: 18),
          GridView.builder(
            itemCount: _sections.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            itemBuilder: (context, index) =>
                _sectionTile(_sections[index], index),
          ),
        ],
      );

  Widget _sectionTile(KnowledgeSection section, int index) {
    final color = _sectionColors[index % _sectionColors.length];
    final documents =
        section.folders.fold<int>(0, (sum, folder) => sum + _count(folder.id));
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _selectedSection = section.name),
        child: Ink(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: color.withValues(alpha: 0.16)),
            boxShadow: <BoxShadow>[
              BoxShadow(
                  color: color.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 7)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(_sectionIcons[index % _sectionIcons.length],
                    color: color),
              ),
              const Spacer(),
              Text(section.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 16,
                      height: 1.08,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink)),
              const SizedBox(height: 7),
              Text('${section.folders.length} dossiers',
                  style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.ink.withValues(alpha: 0.58))),
              Text('$documents documents',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700, color: color)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _folderGrid(KnowledgeSection section) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: <Widget>[
          Text('Dossiers',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink.withValues(alpha: 0.62))),
          const SizedBox(height: 4),
          Text(section.name,
              style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.navy)),
          const SizedBox(height: 18),
          GridView.builder(
            itemCount: section.folders.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.92,
            ),
            itemBuilder: (context, index) =>
                _folderTile(section.folders[index]),
          ),
        ],
      );

  Widget _folderTile(KnowledgeFolder folder) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _selectedFolder = folder.id),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.navy.withValues(alpha: 0.09)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.folder_outlined,
                    color: AppTheme.accent, size: 30),
                const Spacer(),
                Text(folder.label,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14,
                        height: 1.13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink)),
                const SizedBox(height: 8),
                Text('${_count(folder.id)} document(s)',
                    style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.ink.withValues(alpha: 0.58))),
              ],
            ),
          ),
        ),
      );

  String _folderTitle(String? folderId) {
    if (folderId == null) return 'Résultats';
    for (final section in _sections) {
      for (final folder in section.folders) {
        if (folder.id == folderId) return folder.label;
      }
    }
    return folderId;
  }

  Widget _results() {
    final entries = _visibleEntries;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: <Widget>[
        if (_selectedFolder != null)
          TextButton.icon(
            onPressed: () => setState(() => _selectedFolder = null),
            icon: const Icon(Icons.grid_view_outlined),
            label: const Text('Retour aux dossiers'),
          ),
        Text('${entries.length} document(s) trouvé(s)',
            style: TextStyle(color: AppTheme.ink.withValues(alpha: 0.67))),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: Text('Aucun document dans ce dossier.'))),
        for (final entry in entries) _entryTile(entry),
      ],
    );
  }

  Widget _entryTile(KnowledgeEntry entry) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.black.withValues(alpha: 0.06))),
        child: ListTile(
          leading:
              const Icon(Icons.picture_as_pdf_outlined, color: AppTheme.danger),
          title: Text(entry.title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(entry.fileName ?? _folderTitle(entry.rubrique),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => KnowledgeEntryDetailScreen(entry: entry))),
        ),
      );
}
