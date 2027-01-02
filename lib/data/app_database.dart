import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../config/public_test.dart';
import '../utils/app_logger.dart';

import 'seed_data.dart';

/// Base SQLite locale de l'application.
///
/// Fonctionnement offline-first.
///
/// Gestion des espaces :
/// - Candidat
/// - Formateur
/// - Administrateur
///
/// Gestion des formations :
/// - un formateur peut créer plusieurs formations ;
/// - chaque formation possède son propre code d'accès ;
/// - un participant peut rejoindre plusieurs formations ;
/// - un formateur ne voit que les participants de ses formations.
class AppDatabase {
  AppDatabase._({String? overridePath}) : _overridePath = overridePath;

  final String? _overridePath;

  static final AppDatabase instance = AppDatabase._();

  /// Creates an isolated database instance for tests only.
  factory AppDatabase.forTesting(String path) =>
      AppDatabase._(overridePath: path);

  /// Le site a d'abord servi la version de test, à la même adresse : ce nom
  /// évite de mêler ses essais aux vrais comptes dans le même navigateur.
  static const String _dbName =
      kIsWeb && !kPublicTest ? 'preco_pol.db' : 'police_concours_bf.db';

  // V15 :
  // - tarif attendu par formation ;
  // - lien paiement -> formation ;
  // - statut d'accès à la formation piloté par le paiement.
  static const int _dbVersion = 27;

  Database? _db;

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<Database> get database async {
    if (_db != null) {
      return _db!;
    }

    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final path = _overridePath ??
        p.join(
          await getDatabasesPath(),
          _dbName,
        );

    return openDatabase(
      path,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  // =============================================================
  // CREATION
  // =============================================================

  Future<void> _onCreate(
    Database db,
    int version,
  ) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE users (
        id            TEXT PRIMARY KEY,
        name          TEXT,
        email         TEXT UNIQUE,
        target_cycle  TEXT NOT NULL,
        concours_type TEXT NOT NULL DEFAULT 'PRO'
      );
    ''');

    batch.execute('''
      CREATE TABLE subjects (
        id            INTEGER PRIMARY KEY,
        title         TEXT NOT NULL,
        coefficient   INTEGER NOT NULL,
        duration_mins INTEGER NOT NULL
      );
    ''');

    batch.execute('''
      CREATE TABLE categories (
        id             INTEGER PRIMARY KEY,
        subject_id     INTEGER NOT NULL
          REFERENCES subjects(id),
        name           TEXT NOT NULL,
        cycle_restrict TEXT NOT NULL
      );
    ''');

    batch.execute('''
      CREATE TABLE questions (
        id            INTEGER PRIMARY KEY,
        category_id   INTEGER NOT NULL
          REFERENCES categories(id),
        question_text TEXT NOT NULL,
        explanation   TEXT NOT NULL,
        difficulty    INTEGER NOT NULL,
        is_draft      INTEGER NOT NULL DEFAULT 0,
        concours_type TEXT NOT NULL DEFAULT 'TOUS',
        is_premium     INTEGER NOT NULL DEFAULT 0,
        premium_locked INTEGER NOT NULL DEFAULT 0
      );
    ''');

    batch.execute('''
      CREATE TABLE options (
        id          INTEGER PRIMARY KEY,
        question_id INTEGER NOT NULL
          REFERENCES questions(id),
        option_text TEXT NOT NULL,
        is_correct  INTEGER NOT NULL
      );
    ''');

    batch.execute('''
      CREATE TABLE flashcards (
        id             INTEGER PRIMARY KEY,
        category_id    INTEGER NOT NULL
          REFERENCES categories(id),
        cycle_restrict TEXT NOT NULL,
        title          TEXT NOT NULL,
        content        TEXT NOT NULL,
        article_ref    TEXT,
        is_premium     INTEGER NOT NULL DEFAULT 0,
        premium_locked INTEGER NOT NULL DEFAULT 0
      );
    ''');

    batch.execute('''
      CREATE TABLE exam_sessions (
        id            TEXT PRIMARY KEY,
        user_id       TEXT NOT NULL,
        cycle         TEXT NOT NULL,
        started_at    TEXT,
        finished_at   TEXT,
        global_score  REAL,
        is_eliminated INTEGER,
        mention       TEXT
      );
    ''');

    batch.execute('''
      CREATE TABLE exam_results (
        id              TEXT PRIMARY KEY,
        session_id      TEXT NOT NULL
          REFERENCES exam_sessions(id),
        subject_id      INTEGER NOT NULL
          REFERENCES subjects(id),
        score           REAL NOT NULL,
        coefficient     INTEGER NOT NULL,
        is_eliminatory  INTEGER NOT NULL
      );
    ''');

    batch.execute('''
      CREATE TABLE user_progress (
        id                 TEXT PRIMARY KEY,
        user_id            TEXT NOT NULL,
        category_id        INTEGER NOT NULL
          REFERENCES categories(id),
        questions_answered INTEGER NOT NULL DEFAULT 0,
        correct_answers    INTEGER NOT NULL DEFAULT 0,
        success_rate       REAL NOT NULL DEFAULT 0,
        last_practiced_at  TEXT,
        UNIQUE(user_id, category_id)
      );
    ''');

    batch.execute(_createPastPapersSql);
    batch.execute(_createKnowledgeSql);
    batch.execute(_createSettingsSql);
    batch.execute(_createMockExamsSql);
    batch.execute(_createAiExamsSql);
    batch.execute(_createParticipantsSql);
    batch.execute(_createPaymentsSql);
    batch.execute(_createPaymentDeletionsSql);
    batch.execute(_createAdsSql);
    batch.execute(_createFormateurCodesSql);
    batch.execute(_createFormationsSql);
    batch.execute(_createFormationParticipantsSql);
    batch.execute(_createLearningProgramsSql);
    batch.execute(_createLearningSubjectsSql);
    batch.execute(_createLearningModulesSql);
    batch.execute(_createLearningChaptersSql);
    batch.execute(_createLearningContentsSql);
    batch.execute(_createPremiumPlansSql);
    batch.execute(_createPremiumSubscriptionsSql);
    batch.execute(_createFormationForumsSql);
    batch.execute(_createTrainerApplicationsSql);
    batch.execute(_createContentSyncSql);
    batch.execute(_createRemoteProgressSql);
    for (final sql in _indexSql) {
      batch.execute(sql);
    }

    await batch.commit(noResult: true);

    // Import initial offline.
    try {
      await SeedData.populate(db);
    } catch (e) {
      debugPrint(
        'SeedData: import initial ignoré ($e). '
        'Base créée sans contenu.',
      );
    }
  }

  // =============================================================
  // MIGRATIONS
  // =============================================================

  Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // -------------------------------------------------------------
    // V2
    // -------------------------------------------------------------
    if (oldVersion < 2) {
      await _safeExecute(
        db,
        _createPastPapersSql,
      );
    }

    // -------------------------------------------------------------
    // V3
    // -------------------------------------------------------------
    if (oldVersion < 3) {
      await _safeExecute(
        db,
        _createKnowledgeSql,
      );
    }

    // -------------------------------------------------------------
    // V4
    // -------------------------------------------------------------
    if (oldVersion < 4) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE knowledge_entries
        ADD COLUMN file_path TEXT
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE knowledge_entries
        ADD COLUMN file_name TEXT
        ''',
      );
    }

    // -------------------------------------------------------------
    // V5
    // -------------------------------------------------------------
    if (oldVersion < 5) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE past_papers
        ADD COLUMN file_path TEXT
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE past_papers
        ADD COLUMN file_name TEXT
        ''',
      );
    }

    // -------------------------------------------------------------
    // V6
    // -------------------------------------------------------------
    if (oldVersion < 6) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE questions
        ADD COLUMN is_draft
        INTEGER NOT NULL DEFAULT 0
        ''',
      );

      await _safeExecute(
        db,
        _createSettingsSql,
      );
    }

    // -------------------------------------------------------------
    // V7
    // -------------------------------------------------------------
    if (oldVersion < 7) {
      await _safeExecute(
        db,
        _createMockExamsSql,
      );
    }

    // -------------------------------------------------------------
    // V8
    // -------------------------------------------------------------
    if (oldVersion < 8) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE users
        ADD COLUMN concours_type
        TEXT NOT NULL DEFAULT 'PRO'
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE questions
        ADD COLUMN concours_type
        TEXT NOT NULL DEFAULT 'TOUS'
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE past_papers
        ADD COLUMN concours_type
        TEXT NOT NULL DEFAULT 'TOUS'
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE mock_exams
        ADD COLUMN concours_type
        TEXT NOT NULL DEFAULT 'TOUS'
        ''',
      );
    }

    // -------------------------------------------------------------
    // V9
    // -------------------------------------------------------------
    if (oldVersion < 9) {
      await _safeExecute(
        db,
        _createAiExamsSql,
      );
    }

    // -------------------------------------------------------------
    // V10
    // -------------------------------------------------------------
    if (oldVersion < 10) {
      await _safeExecute(
        db,
        _createParticipantsSql,
      );

      await _safeExecute(
        db,
        _createPaymentsSql,
      );

      await _safeExecute(
        db,
        _createAdsSql,
      );
    }

    // -------------------------------------------------------------
    // V11
    // -------------------------------------------------------------
    if (oldVersion < 11) {
      await _safeExecute(
        db,
        _createFormateurCodesSql,
      );
    }

    // -------------------------------------------------------------
    // V12
    // -------------------------------------------------------------
    if (oldVersion < 12) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE mock_exams
        ADD COLUMN rubrique TEXT
        ''',
      );
    }

    // -------------------------------------------------------------
    // V13
    //
    // FORMATIONS + PARTICIPANTS
    // -------------------------------------------------------------
    if (oldVersion < 13) {
      await _safeExecute(
        db,
        _createFormationsSql,
      );

      await _safeExecute(
        db,
        _createFormationParticipantsSql,
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE formateur_codes
        ADD COLUMN used_at TEXT
        ''',
      );
    }

    // -------------------------------------------------------------
    // V14
    //
    // RATTACHEMENT FORMATEUR + MONTANT ATTENDU
    // -------------------------------------------------------------
    if (oldVersion < 14) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE participants
        ADD COLUMN formateur_code TEXT
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE payments
        ADD COLUMN formateur_code TEXT
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE payments
        ADD COLUMN expected_amount REAL NOT NULL DEFAULT 0
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE participants
        SET formateur_code = (
          SELECT f.formateur_code
          FROM formation_participants fp
          INNER JOIN formations f
            ON f.id = fp.formation_id
          WHERE fp.participant_id = participants.id
          ORDER BY fp.joined_at DESC
          LIMIT 1
        )
        WHERE COALESCE(TRIM(formateur_code), '') = ''
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE payments
        SET formateur_code = (
          SELECT p.formateur_code
          FROM participants p
          WHERE p.id = payments.participant_id
          LIMIT 1
        )
        WHERE COALESCE(TRIM(formateur_code), '') = ''
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE payments
        SET expected_amount = amount
        WHERE expected_amount IS NULL OR expected_amount = 0
        ''',
      );
    }

    // -------------------------------------------------------------
    // V15
    //
    // TARIFICATION FORMATION + ACCES PILOTE PAR PAIEMENT
    // -------------------------------------------------------------
    if (oldVersion < 15) {
      await _safeExecute(
        db,
        '''
        ALTER TABLE formations
        ADD COLUMN fee_amount REAL NOT NULL DEFAULT 0
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE payments
        ADD COLUMN formation_id TEXT
        ''',
      );

      await _safeExecute(
        db,
        '''
        ALTER TABLE formation_participants
        ADD COLUMN access_status TEXT NOT NULL DEFAULT 'active'
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE payments
        SET formation_id = (
          SELECT fp.formation_id
          FROM formation_participants fp
          INNER JOIN formations f
            ON f.id = fp.formation_id
          WHERE fp.participant_id = payments.participant_id
            AND (
              COALESCE(TRIM(payments.period), '') = ''
              OR LOWER(f.name) = LOWER(payments.period)
            )
          ORDER BY
            CASE
              WHEN LOWER(f.name) = LOWER(payments.period) THEN 0
              ELSE 1
            END,
            fp.joined_at DESC
          LIMIT 1
        )
        WHERE formation_id IS NULL
          AND participant_id IS NOT NULL
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE formations
        SET fee_amount = COALESCE(
          (
            SELECT MAX(p.expected_amount)
            FROM payments p
            WHERE p.formation_id = formations.id
              AND p.expected_amount > 0
          ),
          (
            SELECT MAX(p.expected_amount)
            FROM payments p
            INNER JOIN formation_participants fp
              ON fp.participant_id = p.participant_id
            WHERE fp.formation_id = formations.id
              AND p.expected_amount > 0
          ),
          0
        )
        WHERE fee_amount IS NULL OR fee_amount = 0
        ''',
      );

      await _safeExecute(
        db,
        '''
        UPDATE formation_participants
        SET access_status = CASE
          WHEN status = 'removed' THEN 'suspended'
          WHEN COALESCE(
            (
              SELECT f.fee_amount
              FROM formations f
              WHERE f.id = formation_participants.formation_id
              LIMIT 1
            ),
            0
          ) <= 0 THEN 'active'
          WHEN EXISTS (
            SELECT 1
            FROM payments p
            WHERE p.participant_id = formation_participants.participant_id
              AND (
                p.formation_id = formation_participants.formation_id
                OR p.formation_id IS NULL
              )
              AND p.status IN ('PAYE', 'PARTIEL')
          ) THEN 'active'
          ELSE 'suspended'
        END
        ''',
      );
    }

    // -------------------------------------------------------------
    // V16 : sessions de formation et demandes d'inscription.
    // -------------------------------------------------------------
    if (oldVersion < 16) {
      await _safeExecute(db,
          '''ALTER TABLE formations ADD COLUMN session_status TEXT NOT NULL DEFAULT 'OPEN' ''');
      await _safeExecute(
          db, '''ALTER TABLE formations ADD COLUMN starts_at TEXT ''');
      await _safeExecute(
          db, '''ALTER TABLE formations ADD COLUMN ends_at TEXT ''');
      await _safeExecute(
          db, '''ALTER TABLE formations ADD COLUMN capacity INTEGER ''');
      await _safeExecute(db,
          '''ALTER TABLE formation_participants ADD COLUMN enrollment_status TEXT NOT NULL DEFAULT 'PENDING' ''');
      await _safeExecute(db,
          '''ALTER TABLE formation_participants ADD COLUMN access_status_v2 TEXT NOT NULL DEFAULT 'LOCKED' ''');
      await _safeExecute(db,
          '''ALTER TABLE formation_participants ADD COLUMN decision_note TEXT ''');
      await _safeExecute(db,
          '''ALTER TABLE formation_participants ADD COLUMN updated_at TEXT ''');
      await _safeExecute(
        db,
        '''
      UPDATE formation_participants
      SET enrollment_status = CASE
        WHEN status = 'active' THEN 'APPROVED'
        WHEN status = 'removed' THEN 'CANCELLED'
        ELSE 'PENDING'
      END,
      access_status_v2 = CASE
        WHEN access_status = 'active' THEN 'ACTIVE'
        WHEN access_status = 'suspended' THEN 'SUSPENDED'
        ELSE 'LOCKED'
      END
      ''',
      );
    }

    // -------------------------------------------------------------
    // V17 : socle métier PRECO-POL (Premium, programmes, forums).
    // -------------------------------------------------------------
    if (oldVersion < 17) {
      await _safeExecute(db, _createLearningProgramsSql);
      await _safeExecute(db, _createLearningSubjectsSql);
      await _safeExecute(db, _createLearningModulesSql);
      await _safeExecute(db, _createLearningChaptersSql);
      await _safeExecute(db, _createLearningContentsSql);
      await _safeExecute(db, _createPremiumPlansSql);
      await _safeExecute(db, _createPremiumSubscriptionsSql);
      await _safeExecute(db, _createFormationForumsSql);
    }

    // V18 : demandes formateur validées par l'administrateur.
    if (oldVersion < 18) {
      await _safeExecute(db, _createTrainerApplicationsSql);
    }

    // V19 : index de lecture pour les parcours les plus consultés.
    if (oldVersion < 19) {
      for (final sql in _indexSql) {
        await _safeExecute(db, sql);
      }
    }

    // V20 : contenus partagés par le serveur.
    if (oldVersion < 20) {
      await _safeExecute(db, _createContentSyncSql);
    }

    // V21 : accès modifié par un paiement, à envoyer au serveur.
    if (oldVersion < 21) {
      await _safeExecute(db,
          '''ALTER TABLE formation_participants ADD COLUMN access_pending INTEGER NOT NULL DEFAULT 0 ''');
    }

    // V22 : progrès obtenus sur les autres appareils du compte.
    if (oldVersion < 22) {
      await _safeExecute(db, _createRemoteProgressSql);
    }

    // V23 : contenus réservés au Premium.
    if (oldVersion < 23) {
      for (final table in const ['past_papers', 'mock_exams']) {
        for (final column in const ['is_premium', 'premium_locked']) {
          await _safeExecute(db,
              'ALTER TABLE $table ADD COLUMN $column INTEGER NOT NULL DEFAULT 0');
        }
      }
    }

    // V24 : informations des sessions et paiements envoyés au serveur.
    if (oldVersion < 24) {
      for (final column in const [
        'center TEXT',
        'next_meeting_at TEXT',
        'listed INTEGER NOT NULL DEFAULT 0',
      ]) {
        await _safeExecute(db, 'ALTER TABLE formations ADD COLUMN $column');
      }
      // Les paiements déjà saisis restent à envoyer.
      await _safeExecute(
          db, "ALTER TABLE payments ADD COLUMN pending TEXT DEFAULT 'v24'");
      await _safeExecute(db, _createPaymentDeletionsSql);
    }

    // V25 : accents des matières et des thèmes livrés avec l'application.
    if (oldVersion < 25) {
      for (final (table, column, before, after) in const [
        (
          'subjects',
          'title',
          'Matiere Professionnelle',
          'Matière professionnelle'
        ),
        (
          'subjects',
          'title',
          'Culture Generale de la Police',
          'Culture générale de la Police'
        ),
        ('categories', 'name', 'Police Judiciaire', 'Police judiciaire'),
        (
          'categories',
          'name',
          'Police Administrative',
          'Police administrative'
        ),
        ('categories', 'name', 'Deontologie', 'Déontologie'),
        (
          'categories',
          'name',
          'Organisation & Discipline',
          'Organisation et discipline'
        ),
        (
          'categories',
          'name',
          'Actualite securitaire',
          'Actualité sécuritaire'
        ),
      ]) {
        await _safeExecute(db,
            "UPDATE $table SET $column = '$after' WHERE $column = '$before'");
      }
    }

    // V26 : cours, fiches et questions réservés au Premium.
    if (oldVersion < 26) {
      for (final table in const [
        'knowledge_entries',
        'flashcards',
        'questions'
      ]) {
        for (final column in const ['is_premium', 'premium_locked']) {
          await _safeExecute(db,
              'ALTER TABLE $table ADD COLUMN $column INTEGER NOT NULL DEFAULT 0');
        }
      }
    }

    // V27 : formules pour les candidats ou les formateurs, suppression.
    if (oldVersion < 27) {
      for (final column in const [
        "premium_plans ADD COLUMN audience TEXT NOT NULL DEFAULT 'CANDIDAT'",
        'premium_plans ADD COLUMN deleted INTEGER NOT NULL DEFAULT 0',
        "premium_subscriptions ADD COLUMN audience TEXT NOT NULL DEFAULT 'CANDIDAT'",
        'premium_subscriptions ADD COLUMN plan_name TEXT',
        'premium_subscriptions ADD COLUMN price REAL',
        'premium_subscriptions ADD COLUMN payment_reference TEXT',
      ]) {
        await _safeExecute(db, 'ALTER TABLE $column');
      }
    }
  }

  // =============================================================
  // EXECUTION SECURISEE
  // =============================================================

  Future<void> _safeExecute(
    Database db,
    String sql,
  ) async {
    try {
      await db.execute(sql);
    } catch (error, stackTrace) {
      logRecoverableError('app_database', error, stackTrace);
      // Migration déjà appliquée ou élément déjà existant.
    }
  }

  // =============================================================
  // FORMATEUR
  // =============================================================

  static const String _createFormateurCodesSql = '''
    CREATE TABLE IF NOT EXISTS formateur_codes (
      code       TEXT PRIMARY KEY,
      label      TEXT,
      active     INTEGER NOT NULL DEFAULT 1,
      used_by    TEXT,
      used_at    TEXT,
      created_at TEXT
    );
  ''';

  // =============================================================
  // PARTICIPANTS
  // =============================================================

  static const String _createParticipantsSql = '''
    CREATE TABLE IF NOT EXISTS participants (
      id            TEXT PRIMARY KEY,
      name          TEXT NOT NULL,
      phone         TEXT,
      email         TEXT,
      cycle         TEXT,
      concours_type TEXT NOT NULL DEFAULT 'PRO',
      formateur_code TEXT,
      groupe        TEXT,
      note          TEXT,
      admitted      INTEGER NOT NULL DEFAULT 0,
      rank_label    TEXT,
      created_at    TEXT
    );
  ''';

  // =============================================================
  // FORMATIONS
  // =============================================================

  /// Une formation appartient à un formateur.
  ///
  /// formateur_code sert d'identifiant local du formateur.
  /// Le code de formation est différent du code formateur.
  static const String _createFormationsSql = '''
    CREATE TABLE IF NOT EXISTS formations (
      id             TEXT PRIMARY KEY,
      formateur_code TEXT NOT NULL,
      code           TEXT NOT NULL UNIQUE,
      name           TEXT NOT NULL,
      description    TEXT,
      fee_amount     REAL NOT NULL DEFAULT 0,
      cycle          TEXT,
      concours_type  TEXT NOT NULL DEFAULT 'PRO',
      active         INTEGER NOT NULL DEFAULT 1,
      session_status TEXT NOT NULL DEFAULT 'OPEN',
      starts_at      TEXT,
      ends_at        TEXT,
      capacity       INTEGER,
      center         TEXT,
      next_meeting_at TEXT,
      listed         INTEGER NOT NULL DEFAULT 0,
      created_at     TEXT
    );
  ''';

  // =============================================================
  // PARTICIPANTS D'UNE FORMATION
  // =============================================================

  /// Relation N-N :
  ///
  /// un participant peut suivre plusieurs formations ;
  /// une formation peut contenir plusieurs participants.
  static const String _createFormationParticipantsSql = '''
    CREATE TABLE IF NOT EXISTS formation_participants (
      id             TEXT PRIMARY KEY,
      formation_id   TEXT NOT NULL
        REFERENCES formations(id) ON DELETE CASCADE,
      participant_id TEXT NOT NULL
        REFERENCES participants(id) ON DELETE CASCADE,
      status         TEXT NOT NULL DEFAULT 'active',
      access_status  TEXT NOT NULL DEFAULT 'active',
      enrollment_status TEXT NOT NULL DEFAULT 'PENDING',
      access_status_v2 TEXT NOT NULL DEFAULT 'LOCKED',
      access_pending INTEGER NOT NULL DEFAULT 0,
      decision_note TEXT,
      joined_at      TEXT,
      updated_at     TEXT,
      UNIQUE(formation_id, participant_id)
    );
  ''';

  // =============================================================
  // PAIEMENTS
  // =============================================================

  static const String _createPaymentsSql = '''
    CREATE TABLE IF NOT EXISTS payments (
      id               TEXT PRIMARY KEY,
      participant_id   TEXT,
      formation_id     TEXT,
      participant_name TEXT NOT NULL,
      amount           REAL NOT NULL DEFAULT 0,
      expected_amount  REAL NOT NULL DEFAULT 0,
      formateur_code   TEXT,
      method           TEXT,
      status           TEXT NOT NULL DEFAULT 'DU',
      period           TEXT,
      note             TEXT,
      paid_at          TEXT,
      created_at       TEXT,
      pending          TEXT DEFAULT 'v24'
    );
  ''';

  /// Paiements supprimés ici, à supprimer aussi du serveur.
  static const String _createPaymentDeletionsSql = '''
    CREATE TABLE IF NOT EXISTS payment_deletions (
      id           TEXT PRIMARY KEY,
      formation_id TEXT NOT NULL
    );
  ''';

  // =============================================================
  // PUBLICITES
  // =============================================================

  static const String _createAdsSql = '''
    CREATE TABLE IF NOT EXISTS ads (
      id         TEXT PRIMARY KEY,
      title      TEXT NOT NULL,
      body       TEXT,
      link       TEXT,
      image_path TEXT,
      active     INTEGER NOT NULL DEFAULT 1,
      created_at TEXT
    );
  ''';

  // =============================================================
  // EPREUVES DE CONCOURS BLANC
  // =============================================================

  static const String _createMockExamsSql = '''
    CREATE TABLE IF NOT EXISTS mock_exams (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      cycle         TEXT NOT NULL,
      subject       TEXT,
      rubrique      TEXT,
      title         TEXT NOT NULL,
      duration_mins INTEGER NOT NULL DEFAULT 120,
      statement     TEXT NOT NULL,
      correction     TEXT NOT NULL DEFAULT '',
      file_path     TEXT,
      file_name     TEXT,
      is_draft      INTEGER NOT NULL DEFAULT 0,
      concours_type TEXT NOT NULL DEFAULT 'TOUS',
      created_at    TEXT,
      is_premium     INTEGER NOT NULL DEFAULT 0,
      premium_locked INTEGER NOT NULL DEFAULT 0
    );
  ''';

  // =============================================================
  // EPREUVES GENEREES PAR IA
  // =============================================================

  static const String _createAiExamsSql = '''
    CREATE TABLE IF NOT EXISTS ai_generated_exams (
      id            TEXT PRIMARY KEY,
      user_id       TEXT,
      cycle         TEXT,
      concours_type TEXT,
      subject       TEXT,
      title         TEXT,
      statement     TEXT NOT NULL,
      correction    TEXT NOT NULL DEFAULT '',
      created_at    TEXT
    );
  ''';

  // =============================================================
  // PARAMETRES
  // =============================================================

  static const String _createSettingsSql = '''
    CREATE TABLE IF NOT EXISTS app_settings (
      key   TEXT PRIMARY KEY,
      value TEXT
    );
  ''';

  // =============================================================
  // ANNALES
  // =============================================================

  static const String _createPastPapersSql = '''
    CREATE TABLE IF NOT EXISTS past_papers (
      id             INTEGER PRIMARY KEY,
      year           INTEGER NOT NULL,
      title          TEXT NOT NULL,
      cycle_restrict TEXT NOT NULL DEFAULT 'TOUS',
      subject        TEXT,
      statement      TEXT NOT NULL,
      correction     TEXT NOT NULL,
      file_path      TEXT,
      file_name      TEXT,
      concours_type  TEXT NOT NULL DEFAULT 'TOUS',
      is_premium     INTEGER NOT NULL DEFAULT 0,
      premium_locked INTEGER NOT NULL DEFAULT 0
    );
  ''';

  // =============================================================
  // BANQUE DE CONNAISSANCES
  // =============================================================

  static const String _createKnowledgeSql = '''
    CREATE TABLE IF NOT EXISTS knowledge_entries (
      id         INTEGER PRIMARY KEY AUTOINCREMENT,
      rubrique   TEXT NOT NULL,
      title      TEXT NOT NULL,
      content    TEXT NOT NULL,
      source_ref TEXT,
      file_path  TEXT,
      file_name  TEXT,
      updated_at TEXT,
      is_premium     INTEGER NOT NULL DEFAULT 0,
      premium_locked INTEGER NOT NULL DEFAULT 0
    );
  ''';
  static const String _createLearningProgramsSql = '''
    CREATE TABLE IF NOT EXISTS learning_programs (
      id TEXT PRIMARY KEY, concours_type TEXT NOT NULL, cycle TEXT NOT NULL,
      name TEXT NOT NULL, version TEXT, active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT, UNIQUE(concours_type, cycle)
    );
  ''';
  static const String _createLearningSubjectsSql = '''
    CREATE TABLE IF NOT EXISTS learning_subjects (
      id TEXT PRIMARY KEY, program_id TEXT NOT NULL REFERENCES learning_programs(id) ON DELETE CASCADE,
      name TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1
    );
  ''';
  static const String _createLearningModulesSql = '''
    CREATE TABLE IF NOT EXISTS learning_modules (
      id TEXT PRIMARY KEY, subject_id TEXT NOT NULL REFERENCES learning_subjects(id) ON DELETE CASCADE,
      name TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1
    );
  ''';
  static const String _createLearningChaptersSql = '''
    CREATE TABLE IF NOT EXISTS learning_chapters (
      id TEXT PRIMARY KEY, module_id TEXT NOT NULL REFERENCES learning_modules(id) ON DELETE CASCADE,
      name TEXT NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1
    );
  ''';
  static const String _createLearningContentsSql = '''
    CREATE TABLE IF NOT EXISTS learning_contents (
      id TEXT PRIMARY KEY, chapter_id TEXT NOT NULL REFERENCES learning_chapters(id) ON DELETE CASCADE,
      content_type TEXT NOT NULL, title TEXT NOT NULL, body TEXT, file_path TEXT,
      is_premium INTEGER NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1, created_at TEXT
    );
  ''';
  static const String _createPremiumPlansSql = '''
    CREATE TABLE IF NOT EXISTS premium_plans (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, duration_days INTEGER NOT NULL,
      price REAL NOT NULL DEFAULT 0, benefits TEXT, active INTEGER NOT NULL DEFAULT 1, created_at TEXT,
      audience TEXT NOT NULL DEFAULT 'CANDIDAT', deleted INTEGER NOT NULL DEFAULT 0
    );
  ''';
  static const String _createPremiumSubscriptionsSql = '''
    CREATE TABLE IF NOT EXISTS premium_subscriptions (
      id TEXT PRIMARY KEY, user_id TEXT NOT NULL, plan_id TEXT NOT NULL REFERENCES premium_plans(id),
      status TEXT NOT NULL DEFAULT 'PENDING', requested_at TEXT, reviewed_at TEXT,
      starts_at TEXT, expires_at TEXT, note TEXT,
      audience TEXT NOT NULL DEFAULT 'CANDIDAT', plan_name TEXT, price REAL, payment_reference TEXT
    );
  ''';
  static const String _createFormationForumsSql = '''
    CREATE TABLE IF NOT EXISTS formation_forums (
      formation_id TEXT PRIMARY KEY REFERENCES formations(id) ON DELETE CASCADE,
      group_id INTEGER, group_name TEXT, status TEXT NOT NULL DEFAULT 'PENDING', created_at TEXT
    );
  ''';

  /// Dernière version de chaque contenu commune à l'appareil et au serveur.
  static const String _createContentSyncSql = '''
    CREATE TABLE IF NOT EXISTS content_sync (
      kind TEXT NOT NULL, local_id INTEGER NOT NULL, key TEXT NOT NULL UNIQUE,
      synced TEXT NOT NULL DEFAULT '', PRIMARY KEY(kind, local_id)
    );
  ''';
  static const String _createRemoteProgressSql = '''
    CREATE TABLE IF NOT EXISTS remote_progress (
      user_id TEXT NOT NULL, category_id INTEGER NOT NULL,
      answered INTEGER NOT NULL, correct INTEGER NOT NULL,
      PRIMARY KEY(user_id, category_id)
    );
  ''';
  static const List<String> _indexSql = [
    'CREATE INDEX IF NOT EXISTS idx_categories_subject ON categories(subject_id)',
    'CREATE INDEX IF NOT EXISTS idx_questions_category ON questions(category_id)',
    'CREATE INDEX IF NOT EXISTS idx_progress_user ON user_progress(user_id)',
    'CREATE INDEX IF NOT EXISTS idx_participants_formateur ON participants(formateur_code)',
    'CREATE INDEX IF NOT EXISTS idx_formations_formateur ON formations(formateur_code)',
    'CREATE INDEX IF NOT EXISTS idx_formations_discovery ON formations(active, session_status, concours_type, cycle)',
    'CREATE INDEX IF NOT EXISTS idx_formation_participants_formation ON formation_participants(formation_id, enrollment_status)',
    'CREATE INDEX IF NOT EXISTS idx_formation_participants_participant ON formation_participants(participant_id, formation_id)',
    'CREATE INDEX IF NOT EXISTS idx_payments_formation_participant ON payments(formation_id, participant_id, status)',
    'CREATE INDEX IF NOT EXISTS idx_payments_formateur ON payments(formateur_code)',
    'CREATE INDEX IF NOT EXISTS idx_knowledge_rubrique ON knowledge_entries(rubrique)',
    'CREATE INDEX IF NOT EXISTS idx_learning_subjects_program ON learning_subjects(program_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_learning_modules_subject ON learning_modules(subject_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_learning_chapters_module ON learning_chapters(module_id, sort_order)',
    'CREATE INDEX IF NOT EXISTS idx_learning_contents_chapter ON learning_contents(chapter_id, active)',
    'CREATE INDEX IF NOT EXISTS idx_premium_subscriptions_user ON premium_subscriptions(user_id, status)',
    'CREATE INDEX IF NOT EXISTS idx_trainer_applications_user ON trainer_applications(user_id, requested_at)',
    'CREATE INDEX IF NOT EXISTS idx_trainer_applications_status ON trainer_applications(status, requested_at)',
  ];
  static const String _createTrainerApplicationsSql = '''
    CREATE TABLE IF NOT EXISTS trainer_applications (
      id TEXT PRIMARY KEY, user_id TEXT NOT NULL, display_name TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'PENDING', note TEXT, requested_at TEXT,
      reviewed_at TEXT, formateur_code TEXT
    );
  ''';
}
