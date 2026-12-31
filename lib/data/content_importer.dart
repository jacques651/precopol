import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sqflite/sqflite.dart';

/// Import du contenu pédagogique depuis un JSON éditable.
///
/// Fichier de référence : `assets/data/content.json`. Pour mettre à jour les
/// questions/annales/banque : éditer ce fichier, relancer l'app, puis écran
/// « Gestion du contenu » → « Réimporter ». L'import REMPLACE le contenu.
class ContentImporter {
  static const String assetPath = 'assets/data/content.json';

  /// Réimport manuel (bouton) : ouvre sa propre transaction. Nb de questions.
  static Future<int> importFromAsset(Database db) async {
    final jsonStr = await rootBundle.loadString(assetPath);
    return importFromJsonString(db, jsonStr);
  }

  static Future<int> importFromJsonString(Database db, String jsonStr) async {
    final data = json.decode(jsonStr) as Map<String, dynamic>;
    // Réimport hors création de base : on encapsule dans UNE transaction.
    return db.transaction((txn) => _apply(txn, data));
  }

  /// Amorçage lors de la création de la base. `onCreate` fournit déjà un
  /// contexte transactionnel : on NE doit PAS ouvrir de transaction imbriquée
  /// (SQLite l'interdit) — on écrit directement via l'exécuteur fourni.
  static Future<int> seedDuringCreate(DatabaseExecutor e) async {
    final jsonStr = await rootBundle.loadString(assetPath);
    final data = json.decode(jsonStr) as Map<String, dynamic>;
    return _apply(e, data);
  }

  /// Applique le contenu (purge + insertion) via l'exécuteur fourni
  /// (Database, Transaction, ou le db de onCreate).
  static Future<int> _apply(
      DatabaseExecutor e, Map<String, dynamic> data) async {
    final subjects = (data['subjects'] as List?) ?? const [];
    final categories = (data['categories'] as List?) ?? const [];
    final questions = (data['questions'] as List?) ?? const [];
    final flashcards = (data['flashcards'] as List?) ?? const [];
    final pastPapers = (data['past_papers'] as List?) ?? const [];
    final knowledge = (data['knowledge_base'] as List?) ?? const [];

    // Purge du contenu et des données dépendantes (banque exclue : préservée).
    // Les résultats d'abord : ils dépendent des thèmes et des épreuves.
    for (final t in [
      'user_progress',
      'exam_results',
      'exam_sessions',
      'options',
      'questions',
      'flashcards',
      'categories',
      'subjects',
    ]) {
      await e.delete(t);
    }
    // Les compteurs repartent de zéro : sous un nouvel identifiant d'appareil,
    // ils n'écrasent pas les totaux déjà gardés par le serveur.
    await e.delete('app_settings',
        where: '"key" = ?', whereArgs: ['progress_device_id']);

    for (final s in subjects) {
      await e.insert('subjects', {
        'id': s['id'],
        'title': s['title'],
        'coefficient': s['coefficient'],
        'duration_mins': s['duration_mins'],
      });
    }
    for (final c in categories) {
      await e.insert('categories', {
        'id': c['id'],
        'subject_id': c['subject_id'],
        'name': c['name'],
        'cycle_restrict': c['cycle_restrict'] ?? 'TOUS',
      });
    }
    var oid = 1;
    var qCount = 0;
    for (final q in questions) {
      await e.insert('questions', {
        'id': q['id'],
        'category_id': q['category_id'],
        'question_text': q['question'],
        'explanation': q['explanation'] ?? '',
        'difficulty': q['difficulty'] ?? 1,
        'concours_type': q['concours_type'] ?? 'TOUS',
      });
      final opts = (q['options'] as List?) ?? const [];
      for (final o in opts) {
        await e.insert('options', {
          'id': oid++,
          'question_id': q['id'],
          'option_text': o['text'],
          'is_correct': (o['correct'] == true) ? 1 : 0,
        });
      }
      qCount++;
    }
    for (final f in flashcards) {
      await e.insert('flashcards', {
        'id': f['id'],
        'category_id': f['category_id'],
        'cycle_restrict': f['cycle_restrict'] ?? 'TOUS',
        'title': f['title'],
        'content': f['content'],
        'article_ref': f['article_ref'],
      });
    }
    for (final pp in pastPapers) {
      await e.insert(
        'past_papers',
        {
          'id': pp['id'],
          'year': pp['year'],
          'title': pp['title'],
          'cycle_restrict': pp['cycle_restrict'] ?? 'TOUS',
          'subject': pp['subject'],
          'statement': pp['statement'] ?? '',
          'correction': pp['correction'] ?? '',
          'file_path': pp['file_path'],
          'file_name': pp['file_name'],
          'concours_type': pp['concours_type'] ?? 'TOUS',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    // Banque de données : INSERT OR REPLACE par id (préserve les ajouts admin).
    for (final k in knowledge) {
      await e.insert(
        'knowledge_entries',
        {
          'id': k['id'],
          'rubrique': k['rubrique'] ?? 'Autre',
          'title': k['title'],
          'content': k['content'],
          'source_ref': k['source_ref'],
          'file_path': k['file_path'],
          'file_name': k['file_name'],
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return qCount;
  }
}
