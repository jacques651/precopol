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
                      trailing: const Icon(Icons.chevron_right),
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

  Future<void> _add() async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                content: TextField(
                    controller: controller,
                    decoration: const InputDecoration(labelText: 'Nom')),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Ajouter'))
                ]));
    if (ok == true && controller.text.trim().isNotEmpty) {
      if (widget.table == 'learning_subjects') {
        await _repo.addSubject(widget.parentId, controller.text);
      } else if (widget.table == 'learning_modules') {
        await _repo.addModule(widget.parentId, controller.text);
      } else {
        await _repo.addChapter(widget.parentId, controller.text);
      }
      await _load();
    }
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
        floatingActionButton:
            FloatingActionButton(onPressed: _add, child: const Icon(Icons.add)),
        body: PageBody(
            child: ListView(children: [
          for (final item in _items)
            ListTile(
                title: Text(item['name'] as String),
                trailing: next == null ? null : const Icon(Icons.chevron_right),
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
