import '../../models/knowledge_entry.dart';
import '../app_database.dart';
import '../premium_access.dart';

/// Accès à la banque de données documentaire (consultation + administration).
///
/// La méthode [ragContext] fournit les extraits pertinents pour que
/// l'assistant IA (Phase 2) récupère les extraits pertinents avant de répondre.
class KnowledgeRepository {
  /// Recherche avec filtre optionnel par rubrique et texte (titre + contenu).
  /// Un cours Premium reste dans la liste sans abonnement, mais sans son texte.
  Future<List<KnowledgeEntry>> search(
      {String query = '', String? rubrique}) async {
    final db = await AppDatabase.instance.database;
    final where = <String>[];
    final args = <Object?>[];
    if (rubrique != null && rubrique.isNotEmpty) {
      where.add('rubrique = ?');
      args.add(rubrique);
    }
    if (query.trim().isNotEmpty) {
      where.add('(title LIKE ? OR content LIKE ?)');
      final like = '%${query.trim()}%';
      args
        ..add(like)
        ..add(like);
    }
    final rows = await db.query(
      'knowledge_entries',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'rubrique ASC, title ASC',
    );
    final open = await PremiumAccess.isOpen();
    return [for (final row in rows) KnowledgeEntry.fromMap(row, open: open)];
  }

  Future<List<String>> rubriquesInUse() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
        'SELECT DISTINCT rubrique FROM knowledge_entries ORDER BY rubrique');
    return rows.map((r) => r['rubrique'] as String).toList();
  }

  /// Déplace les documents lors du renommage d'un dossier.
  Future<void> renameRubrique(String previous, String next) async {
    final db = await AppDatabase.instance.database;
    await db.update(
      'knowledge_entries',
      {'rubrique': next},
      where: 'rubrique = ?',
      whereArgs: [previous],
    );
  }

  Future<int> add(KnowledgeEntry e) async {
    final db = await AppDatabase.instance.database;
    return db.insert(
        'knowledge_entries', {...e.toMap(), if (e.isPremium) 'is_premium': 1});
  }

  /// Sans [isPremium], le réglage Premium du cours reste le même.
  Future<void> update(KnowledgeEntry e, {bool? isPremium}) async {
    final db = await AppDatabase.instance.database;
    await db.update(
        'knowledge_entries',
        {
          ...e.toMap(),
          if (isPremium != null) 'is_premium': isPremium ? 1 : 0,
        },
        where: 'id = ?',
        whereArgs: [e.id]);
  }

  Future<void> delete(int id) async {
    final db = await AppDatabase.instance.database;
    await db.delete('knowledge_entries', where: 'id = ?', whereArgs: [id]);
  }

  static const Set<String> _stop = {
    'les',
    'des',
    'une',
    'un',
    'le',
    'la',
    'de',
    'du',
    'au',
    'aux',
    'et',
    'que',
    'qui',
    'quel',
    'quelle',
    'quels',
    'quelles',
    'est',
    'ce',
    'ca',
    'qu',
    'pour',
    'avec',
    'dans',
    'sur',
    'par',
    'son',
    'ses',
    'nos',
    'vos',
    'the',
    'and',
    'quoi',
    'comment',
    'pourquoi',
    'quand',
    'sont',
    'être',
  };

  List<String> _keywords(String q) {
    return q
        .toLowerCase()
        .replaceAll(RegExp(r"[^0-9a-zàâäéèêëïîôöùûüç\s]"), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 3 && !_stop.contains(w))
        .toList();
  }

  /// Correspondance sur MOT ENTIER (évite « vol » trouvé dans « volonté »).
  RegExp _wordRe(String k) => RegExp(
        '(?<![0-9a-zàâäéèêëïîôöùûüç])${RegExp.escape(k)}'
        '(?![0-9a-zàâäéèêëïîôöùûüç])',
      );

  static const List<String> _defCues = [
    ' est ',
    ' désigne ',
    ' consiste ',
    ' s\'entend ',
    ' se définit ',
    ' constitue ',
    ' signifie ',
    ' coupable de ',
    ' entend par ',
    ' défini ',
    ' définit ',
    ' réputé ',
    ' considéré comme ',
    ' punit ',
  ];

  /// Rassemble PLUSIEURS extraits autour des occurrences (mot entier),
  /// en priorisant celles qui ressemblent à une définition
  /// (« vol est la soustraction… »).
  String _snippet(String text, List<String> kws, int window) {
    final lower = text.toLowerCase();
    final hits = <int>[];
    for (final k in kws) {
      for (final m in _wordRe(k).allMatches(lower)) {
        hits.add(m.start);
      }
    }
    if (hits.isEmpty) {
      return text.length <= window ? text : text.substring(0, window);
    }
    int cueScore(int p) {
      final s = (p - 35) < 0 ? 0 : p - 35;
      final e = (p + 45) > lower.length ? lower.length : p + 45;
      final around = lower.substring(s, e);
      for (final c in _defCues) {
        if (around.contains(c)) return 2;
      }
      return 1;
    }

    hits.sort((a, b) => cueScore(b).compareTo(cueScore(a)));
    const half = 280;
    final ranges = <List<int>>[];
    for (final p in hits) {
      var s = p - half;
      if (s < 0) s = 0;
      var e = p + half;
      if (e > text.length) e = text.length;
      ranges.add([s, e]);
      final total = ranges.fold<int>(0, (t, r) => t + (r[1] - r[0]));
      if (total >= window) break;
    }
    ranges.sort((a, b) => a[0].compareTo(b[0]));
    final merged = <List<int>>[];
    for (final r in ranges) {
      if (merged.isNotEmpty && r[0] <= merged.last[1] + 20) {
        if (r[1] > merged.last[1]) merged.last[1] = r[1];
      } else {
        merged.add([r[0], r[1]]);
      }
    }
    final parts = <String>[];
    for (final r in merged) {
      final prefix = r[0] > 0 ? '…' : '';
      final suffix = r[1] < text.length ? '…' : '';
      parts.add('$prefix${text.substring(r[0], r[1])}$suffix');
    }
    return parts.join('\n');
  }

  /// Contexte pour l'assistant : extraits pertinents (autour des mots-clés)
  /// et intitulés sources. Ne renvoie que des fiches ayant du texte.
  Future<({String context, List<String> sources})> ragContext(
    String query, {
    int maxEntries = 4,
    int windowChars = 2400,
  }) async {
    final all = await search();
    final kws = _keywords(query);
    if (kws.isEmpty) return (context: '', sources: <String>[]);

    final scored = <({KnowledgeEntry e, int score})>[];
    for (final e in all) {
      if (e.content.trim().isEmpty) continue;
      final hay = '${e.title} ${e.content}'.toLowerCase();
      var sc = 0;
      for (final k in kws) {
        sc += _wordRe(k).allMatches(hay).length;
      }
      if (sc > 0) scored.add((e: e, score: sc));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    final top = scored.take(maxEntries).toList();

    final buf = StringBuffer();
    final sources = <String>[];
    for (final s in top) {
      sources.add(s.e.title);
      buf.writeln('### ${s.e.title}');
      buf.writeln(_snippet(s.e.content, kws, windowChars));
      buf.writeln();
    }
    return (context: buf.toString(), sources: sources);
  }
}
