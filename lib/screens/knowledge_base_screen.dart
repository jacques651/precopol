import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../widgets/premium_gate.dart';
import '../data/repositories/knowledge_repository.dart';
import '../data/repositories/knowledge_taxonomy_repository.dart';
import '../models/knowledge_entry.dart';
import '../models/knowledge_taxonomy.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/tile_grid.dart';
import 'knowledge_structure_admin_screen.dart';
import 'knowledge_entry_detail_screen.dart';

/// Banque documentaire PRECO-POL, organisée par pôles et dossiers métier.
class KnowledgeBaseScreen extends StatefulWidget {
  const KnowledgeBaseScreen({super.key});

  @override
  State<KnowledgeBaseScreen> createState() => _KnowledgeBaseScreenState();
}

class _KnowledgeBaseScreenState extends State<KnowledgeBaseScreen> {
  static List<Color> get _sectionColors => <Color>[
        AppTheme.primary,
        AppTheme.success,
        AppTheme.info,
        AppTheme.danger,
        AppTheme.accent,
        AppTheme.violet,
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
            : section?.name ?? 'Cours et documents'),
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
      body: PageBody(
          child: _loading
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
                )),
    );
  }

  Widget _sectionGrid() => ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: <Widget>[
          Text(
            'Explorer la documentation',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary),
          ),
          const SizedBox(height: 6),
          Text(
            '${_entries.length} document(s) classé(s) dans les pôles métier.',
            style: TextStyle(color: AppTheme.muted),
          ),
          const SizedBox(height: 18),
          GridView.builder(
            itemCount: _sections.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount:
                  TileGrid.columnsFor(MediaQuery.sizeOf(context).width),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: MediaQuery.textScalerOf(context).scale(190),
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
            color: AppTheme.card,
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
                  style: TextStyle(
                      fontSize: 16,
                      height: 1.08,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink)),
              const SizedBox(height: 7),
              Text('${section.folders.length} dossiers',
                  style: TextStyle(fontSize: 12, color: AppTheme.muted)),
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
                  color: AppTheme.muted)),
          const SizedBox(height: 4),
          Text(section.name,
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary)),
          const SizedBox(height: 18),
          GridView.builder(
            itemCount: section.folders.length,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount:
                  TileGrid.columnsFor(MediaQuery.sizeOf(context).width),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: MediaQuery.textScalerOf(context).scale(190),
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
              color: AppTheme.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.folder_outlined, color: AppTheme.accent, size: 30),
                const Spacer(),
                Text(folder.label,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        height: 1.13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink)),
                const SizedBox(height: 8),
                Text('${_count(folder.id)} document(s)',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted)),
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
            style: TextStyle(color: AppTheme.muted)),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: Text('Aucun document dans ce dossier.'))),
        for (final entry in entries) _entryTile(entry),
      ],
    );
  }

  Widget _entryTile(KnowledgeEntry entry) => Card(
        child: ListTile(
          leading: Icon(Icons.picture_as_pdf_outlined, color: AppTheme.danger),
          title: Text(entry.title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(entry.fileName ?? _folderTitle(entry.rubrique),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (entry.isPremium) const PremiumBadge(),
            Icon(entry.closed ? Icons.lock_outline : Icons.chevron_right,
                color: AppTheme.muted),
          ]),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => KnowledgeEntryDetailScreen(entry: entry))),
        ),
      );
}
