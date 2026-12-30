import 'package:sqflite/sqflite.dart';

import 'content_importer.dart';

/// Amorçage initial : importe le contenu depuis assets/data/content.json.
/// Utilise seedDuringCreate car onCreate est déjà dans une transaction.
class SeedData {
  static Future<void> populate(DatabaseExecutor db) async {
    await ContentImporter.seedDuringCreate(db);
  }
}
