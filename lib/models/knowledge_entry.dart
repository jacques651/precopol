import 'knowledge_taxonomy.dart';

/// Entrée de la banque de données documentaire (par rubrique).
///
/// [filePath] pointe vers une copie locale du document importé (PDF/txt/md),
/// que l'utilisateur peut ouvrir. [content] reste le texte extrait (recherche
/// + futur assistant IA).
class KnowledgeEntry {
  final int? id;
  final String rubrique;
  final String title;
  final String content;
  final String? sourceRef;
  final String? filePath;
  final String? fileName;

  const KnowledgeEntry({
    this.id,
    required this.rubrique,
    required this.title,
    required this.content,
    this.sourceRef,
    this.filePath,
    this.fileName,
  });

  factory KnowledgeEntry.fromMap(Map<String, Object?> m) => KnowledgeEntry(
        id: m['id'] as int?,
        rubrique: (m['rubrique'] as String?) ?? 'Autre',
        title: (m['title'] as String?) ?? '',
        content: (m['content'] as String?) ?? '',
        sourceRef: m['source_ref'] as String?,
        filePath: m['file_path'] as String?,
        fileName: m['file_name'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'rubrique': rubrique,
        'title': title,
        'content': content,
        'source_ref': sourceRef,
        'file_path': filePath,
        'file_name': fileName,
        'updated_at': DateTime.now().toIso8601String(),
      };
}

/// Sous-rubriques standard de la banque de données.
const List<String> kRubriques = kKnowledgeTaxonomyLeaves;
