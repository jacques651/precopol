import 'dart:convert';
import '../../utils/app_logger.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/knowledge_taxonomy.dart';
import 'knowledge_repository.dart';

/// Arborescence documentaire persistante, modifiable par l'administrateur.
class KnowledgeTaxonomyRepository {
  static const _storageKey = 'knowledge_taxonomy_v1';
  final _knowledge = KnowledgeRepository();

  Future<List<KnowledgeSection>> getAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      const defaults = kKnowledgeTaxonomy;
      await _save(defaults);
      return defaults;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final sections = decoded
          .whereType<Map>()
          .map((value) {
            final map = Map<String, dynamic>.from(value);
            final folders = (map['folders'] as List<dynamic>? ??
                    const <dynamic>[])
                .whereType<Map>()
                .map((folder) {
                  final folderMap = Map<String, dynamic>.from(folder);
                  return KnowledgeFolder(
                    id: folderMap['id']?.toString() ?? '',
                    label: folderMap['label']?.toString() ?? '',
                  );
                })
                .where(
                    (folder) => folder.id.isNotEmpty && folder.label.isNotEmpty)
                .toList();
            return KnowledgeSection(
                name: map['name']?.toString() ?? '', folders: folders);
          })
          .where((section) => section.name.isNotEmpty)
          .toList();
      return sections.isEmpty ? kKnowledgeTaxonomy : sections;
    } catch (error, stackTrace) {
      logRecoverableError('knowledge_taxonomy_repository', error, stackTrace);
      return kKnowledgeTaxonomy;
    }
  }

  Future<List<String>> folderIds() async {
    final sections = await getAll();
    return [
      for (final section in sections)
        for (final folder in section.folders) folder.id
    ];
  }

  Future<void> createSection(String name) async {
    final sections = await getAll();
    final clean = _clean(name);
    _ensure(clean.isNotEmpty, 'Le nom du pôle est requis.');
    _ensure(!_containsSection(sections, clean), 'Ce pôle existe déjà.');
    await _save(
        [...sections, KnowledgeSection(name: clean, folders: const [])]);
  }

  Future<void> renameSection(String previousName, String nextName) async {
    final sections = await getAll();
    final clean = _clean(nextName);
    _ensure(clean.isNotEmpty, 'Le nom du pôle est requis.');
    _ensure(!_containsSection(sections, clean, except: previousName),
        'Ce pôle existe déjà.');
    await _save(sections
        .map((section) => section.name == previousName
            ? KnowledgeSection(name: clean, folders: section.folders)
            : section)
        .toList());
  }

  Future<void> createFolder(String sectionName, String label) async {
    final sections = await getAll();
    final clean = _clean(label);
    _ensure(clean.isNotEmpty, 'Le nom du dossier est requis.');
    final section =
        sections.where((item) => item.name == sectionName).firstOrNull;
    if (section == null) throw StateError('Pôle introuvable.');
    _ensure(
        !section.folders
            .any((folder) => folder.label.toLowerCase() == clean.toLowerCase()),
        'Ce dossier existe déjà dans ce pôle.');
    final id = '$sectionName · $clean';
    await _save(sections
        .map((item) => item.name == sectionName
            ? KnowledgeSection(name: item.name, folders: [
                ...item.folders,
                KnowledgeFolder(id: id, label: clean)
              ])
            : item)
        .toList());
  }

  Future<void> renameFolder(
      {required String sectionName,
      required KnowledgeFolder folder,
      required String nextLabel}) async {
    final sections = await getAll();
    final clean = _clean(nextLabel);
    _ensure(clean.isNotEmpty, 'Le nom du dossier est requis.');
    final section =
        sections.where((item) => item.name == sectionName).firstOrNull;
    if (section == null) throw StateError('Pôle introuvable.');
    _ensure(
        !section.folders.any((item) =>
            item.id != folder.id &&
            item.label.toLowerCase() == clean.toLowerCase()),
        'Ce dossier existe déjà dans ce pôle.');
    final nextId = '$sectionName · $clean';
    await _knowledge.renameRubrique(folder.id, nextId);
    await _save(sections
        .map((item) => item.name == sectionName
            ? KnowledgeSection(
                name: item.name,
                folders: item.folders
                    .map((current) => current.id == folder.id
                        ? KnowledgeFolder(id: nextId, label: clean)
                        : current)
                    .toList())
            : item)
        .toList());
  }

  bool _containsSection(List<KnowledgeSection> sections, String name,
          {String? except}) =>
      sections.any((section) =>
          section.name.toLowerCase() == name.toLowerCase() &&
          section.name != except);

  String _clean(String value) => value.trim().replaceAll(RegExp(r'\s+'), ' ');

  void _ensure(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  Future<void> _save(List<KnowledgeSection> sections) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _storageKey,
        jsonEncode(sections
            .map((section) => {
                  'name': section.name,
                  'folders': section.folders
                      .map((folder) => {'id': folder.id, 'label': folder.label})
                      .toList(),
                })
            .toList()));
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
