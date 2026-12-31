import 'package:flutter/material.dart';

import '../data/repositories/learning_repository.dart';
import '../models/enums.dart';
import '../widgets/page_body.dart';

class LearningAdminScreen extends StatefulWidget {
  const LearningAdminScreen({super.key});
  @override
  State<LearningAdminScreen> createState() => _LearningAdminScreenState();
}

class _LearningAdminScreenState extends State<LearningAdminScreen> {
  final _repo = LearningRepository();
  List<Map<String, Object?>> _programs = [];
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final values = await _repo.programs();
    if (mounted) {
      setState(() {
        _programs = values;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    var type = ConcoursType.direct;
    var cycle = Cycle.officier;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, setD) => AlertDialog(
                    title: const Text('Créer un programme'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      DropdownButtonFormField<ConcoursType>(
                          initialValue: type,
                          items: ConcoursType.values
                              .map((item) => DropdownMenuItem(
                                  value: item, child: Text(item.label)))
                              .toList(),
                          onChanged: (value) => setD(() {
                                type = value ?? type;
                                if (!type.corps.contains(cycle)) {
                                  cycle = type.corps.first;
                                }
                              })),
                      DropdownButtonFormField<Cycle>(
                          initialValue: cycle,
                          items: type.corps
                              .map((item) => DropdownMenuItem(
                                  value: item, child: Text(item.label)))
                              .toList(),
                          onChanged: (value) =>
                              setD(() => cycle = value ?? cycle))
                    ]),
                    actions: [
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Créer'))
                    ])));
    if (ok == true) {
      await _repo.ensureProgram(type, cycle);
      await _load();
    }
  }

  Future<void> _delete(Map<String, Object?> program) async {
    if (!await _confirmDelete(context, program['name'] as String)) return;
    await _repo.delete('learning_programs', program['id'] as String);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Programmes pédagogiques')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _create,
          icon: const Icon(Icons.add),
          label: const Text('Programme')),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _programs.length,
                  itemBuilder: (context, index) {
                    final program = _programs[index];
                    return Card(
                        child: ListTile(
                      title: Text(program['name'] as String),
                      subtitle: Text(
                          '${program['concours_type']} · ${program['cycle']}'),
                      trailing: IconButton(
                          tooltip: 'Supprimer le programme',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(program)),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LearningNodesScreen(
                                  table: 'learning_subjects',
                                  foreignKey: 'program_id',
                                  parentId: program['id'] as String,
                                  title: 'Matières'))),
                    ));
                  },
                )),
    );
  }
}

Future<bool> _confirmDelete(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('« $name » et tout ce qu\'il contient seront supprimés.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Supprimer')),
        ],
      ),
    ) ??
    false;

class LearningNodesScreen extends StatefulWidget {
  final String table, foreignKey, parentId, title;
  const LearningNodesScreen(
      {super.key,
      required this.table,
      required this.foreignKey,
      required this.parentId,
      required this.title});
  @override
  State<LearningNodesScreen> createState() => _LearningNodesScreenState();
}

class _LearningNodesScreenState extends State<LearningNodesScreen> {
  final _repo = LearningRepository();
  List<Map<String, Object?>> _items = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final values =
        await _repo.children(widget.table, widget.foreignKey, widget.parentId);
    if (mounted) {
      setState(() => _items = values);
    }
  }

  Future<void> _edit([Map<String, Object?>? item]) async {
    final controller = TextEditingController(text: item?['name'] as String?);
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                content: TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Nom')),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(item == null ? 'Ajouter' : 'Enregistrer'))
                ]));
    if (ok == true && controller.text.trim().isNotEmpty) {
      if (item != null) {
        await _repo.rename(widget.table, item['id'] as String, controller.text);
      } else if (widget.table == 'learning_subjects') {
        await _repo.addSubject(widget.parentId, controller.text);
      } else if (widget.table == 'learning_modules') {
        await _repo.addModule(widget.parentId, controller.text);
      } else {
        await _repo.addChapter(widget.parentId, controller.text);
      }
      await _load();
    }
  }

  Future<void> _delete(Map<String, Object?> item) async {
    if (!await _confirmDelete(context, item['name'] as String)) return;
    await _repo.delete(widget.table, item['id'] as String);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final next = widget.table == 'learning_subjects'
        ? ('learning_modules', 'subject_id', 'Modules')
        : widget.table == 'learning_modules'
            ? ('learning_chapters', 'module_id', 'Chapitres')
            : null;
    return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        floatingActionButton: FloatingActionButton(
            tooltip: 'Ajouter', onPressed: _edit, child: const Icon(Icons.add)),
        body: PageBody(
            child: ListView(children: [
          for (final item in _items)
            ListTile(
                title: Text(item['name'] as String),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      tooltip: 'Renommer',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _edit(item)),
                  IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(item)),
                  if (next != null) const Icon(Icons.chevron_right),
                ]),
                onTap: next == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => LearningNodesScreen(
                                table: next.$1,
                                foreignKey: next.$2,
                                parentId: item['id'] as String,
                                title: next.$3))))
        ])));
  }
}
