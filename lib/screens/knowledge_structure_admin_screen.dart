import 'package:flutter/material.dart';

import '../data/repositories/knowledge_taxonomy_repository.dart';
import '../models/knowledge_taxonomy.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import 'knowledge_admin_screen.dart';

/// Administration de la structure : pôles, dossiers et accès à l'import.
class KnowledgeStructureAdminScreen extends StatefulWidget {
  const KnowledgeStructureAdminScreen({super.key});

  @override
  State<KnowledgeStructureAdminScreen> createState() =>
      _KnowledgeStructureAdminScreenState();
}

class _KnowledgeStructureAdminScreenState
    extends State<KnowledgeStructureAdminScreen> {
  final _repository = KnowledgeTaxonomyRepository();
  List<KnowledgeSection> _sections = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sections = await _repository.getAll();
    if (!mounted) return;
    setState(() {
      _sections = sections;
      _loading = false;
    });
  }

  Future<void> _editText(
      {required String title,
      required String initial,
      required Future<void> Function(String value) save}) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(border: OutlineInputBorder())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Enregistrer')),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    try {
      await save(value);
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', ''))));
      }
    }
  }

  Future<void> _openImport(KnowledgeFolder folder) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => KnowledgeAdminScreen(initialRubrique: folder.id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Structure de la banque')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _editText(
              title: 'Nouveau pôle',
              initial: '',
              save: _repository.createSection),
          icon: const Icon(Icons.create_new_folder_outlined),
          label: const Text('Nouveau pôle'),
        ),
        body: PageBody(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    children: [
                      Text('Pôles et dossiers',
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary)),
                      const SizedBox(height: 6),
                      const Text(
                          'Créez ou renommez les pôles, puis ajoutez des dossiers et importez leurs documents.'),
                      const SizedBox(height: 18),
                      for (final section in _sections) _sectionCard(section),
                    ],
                  )),
      );

  Widget _sectionCard(KnowledgeSection section) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ExpansionTile(
          leading: Icon(Icons.folder_copy_outlined, color: AppTheme.primary),
          title: Text(section.name,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${section.folders.length} dossier(s)'),
          trailing: PopupMenuButton<String>(
            onSelected: (action) {
              if (action == 'rename') {
                _editText(
                    title: 'Renommer le pôle',
                    initial: section.name,
                    save: (value) =>
                        _repository.renameSection(section.name, value));
              }
              if (action == 'add') {
                _editText(
                    title: 'Nouveau dossier',
                    initial: '',
                    save: (value) =>
                        _repository.createFolder(section.name, value));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'add', child: Text('Ajouter un dossier')),
              PopupMenuItem(value: 'rename', child: Text('Renommer le pôle')),
            ],
          ),
          children: [
            if (section.folders.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Aucun dossier. Utilisez le menu pour en créer un.')),
            for (final folder in section.folders)
              ListTile(
                leading: Icon(Icons.folder_outlined, color: AppTheme.accent),
                title: Text(folder.label),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'import') _openImport(folder);
                    if (action == 'rename') {
                      _editText(
                          title: 'Renommer le dossier',
                          initial: folder.label,
                          save: (value) => _repository.renameFolder(
                              sectionName: section.name,
                              folder: folder,
                              nextLabel: value));
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                        value: 'import', child: Text('Importer un fichier')),
                    PopupMenuItem(
                        value: 'rename', child: Text('Renommer le dossier')),
                  ],
                ),
                onTap: () => _openImport(folder),
              ),
          ],
        ),
      );
}
