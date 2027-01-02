import '../config/public_test.dart';
import '../models/enums.dart';
import 'app_database.dart';
import 'repositories/premium_repository.dart';
import 'repositories/user_repository.dart';

/// Ce que la personne qui utilise l'application peut lire des contenus Premium.
///
/// Le serveur n'envoie déjà la partie réservée qu'aux abonnés. Ce contrôle vaut
/// pour ce qui est resté sur l'appareil, par exemple après un abonnement.
abstract final class PremiumAccess {
  /// Espace ouvert, tenu à jour par `AppState`.
  static UserRole role = UserRole.candidat;

  static Future<bool> isOpen() async {
    if (kPublicTest || role != UserRole.candidat) return true;
    final user = await UserRepository().currentUser();
    return user != null &&
        (await PremiumRepository().statusFor(user.id)).isActive;
  }
}

/// Contenus que l'administrateur peut réserver aux abonnés. Les fichiers de la
/// médiathèque ont leur propre réglage, `LibraryService.setPremium`.
enum PremiumKind {
  courses('knowledge_entries', 'Cours'),
  flashcards('flashcards', 'Fiches'),
  questions('questions', 'Questions'),
  pastPapers('past_papers', 'Annales'),
  mockExams('mock_exams', 'Examens blancs');

  const PremiumKind(this.table, this.label);

  final String table;
  final String label;
}

typedef PremiumCount = ({int free, int premium});
typedef PremiumTitle = ({int id, String title, String detail, bool premium});

class PremiumContents {
  /// Contenus publiés d'un type, pour que l'administrateur choisisse.
  Future<List<PremiumTitle>> titles(PremiumKind kind) async {
    final db = await AppDatabase.instance.database;
    final (title, detail, drafts) = switch (kind) {
      PremiumKind.courses => ('c.title', 'c.rubrique', false),
      PremiumKind.questions => (
          'c.question_text',
          '(SELECT name FROM categories WHERE categories.id = c.category_id)',
          true
        ),
      PremiumKind.flashcards => (
          'c.title',
          '(SELECT name FROM categories WHERE categories.id = c.category_id)',
          false
        ),
      PremiumKind.pastPapers => ('c.title', 'CAST(c.year AS TEXT)', false),
      PremiumKind.mockExams => ('c.title', 'c.subject', true),
    };
    final rows = await db.rawQuery(
        'SELECT c.id, $title AS title, $detail AS detail, c.is_premium '
        'FROM ${kind.table} c ${drafts ? 'WHERE c.is_draft = 0 ' : ''}'
        'ORDER BY detail, c.id');
    return [
      for (final row in rows)
        (
          id: row['id'] as int,
          title: (row['title'] as String?) ?? '',
          detail: (row['detail'] as String?) ?? '',
          premium: row['is_premium'] == 1,
        ),
    ];
  }

  /// Réserve ces contenus au Premium, ou les rend gratuits. Comme toute
  /// modification, le choix part chez les candidats avec « Publier ».
  Future<void> setPremium(PremiumKind kind, Iterable<int> ids,
      {required bool premium}) async {
    final db = await AppDatabase.instance.database;
    final batch = db.batch();
    for (final id in ids) {
      batch.update(kind.table, {'is_premium': premium ? 1 : 0},
          where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  /// Contenus gratuits et Premium de chaque type, sans les brouillons. Avec
  /// [cycle] et [concoursType], seulement ceux de ce concours.
  Future<Map<PremiumKind, PremiumCount>> counts(
      {Cycle? cycle, ConcoursType? concoursType}) async {
    final db = await AppDatabase.instance.database;
    Future<PremiumCount> count(PremiumKind kind) async {
      final cycleColumn = switch (kind) {
        PremiumKind.courses => null,
        PremiumKind.questions => '(SELECT cycle_restrict FROM categories '
            'WHERE categories.id = questions.category_id)',
        PremiumKind.mockExams => 'cycle',
        _ => 'cycle_restrict',
      };
      final hasType =
          kind != PremiumKind.courses && kind != PremiumKind.flashcards;
      final hasDrafts =
          kind == PremiumKind.questions || kind == PremiumKind.mockExams;
      final row = (await db.rawQuery('''
        SELECT COUNT(*) AS total, COALESCE(SUM(is_premium), 0) AS premium
        FROM ${kind.table} WHERE 1 = 1
        ${hasDrafts ? 'AND is_draft = 0' : ''}
        ${cycle == null || cycleColumn == null ? '' : "AND $cycleColumn IN ('TOUS', ?)"}
        ${concoursType == null || !hasType ? '' : "AND concours_type IN ('TOUS', ?)"}
      ''', [
        if (cycle != null && cycleColumn != null) cycle.code,
        if (concoursType != null && hasType) concoursType.code,
      ]))
          .single;
      final premium = row['premium'] as int;
      return (free: (row['total'] as int) - premium, premium: premium);
    }

    return {for (final kind in PremiumKind.values) kind: await count(kind)};
  }
}
