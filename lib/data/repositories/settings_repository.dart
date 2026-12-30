import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../app_database.dart';
import '../../utils/app_logger.dart';

/// Repository des paramètres locaux de l'application.
///
/// Stockage clé / valeur dans la table `app_settings`.
class SettingsRepository {
  // ============================================================
  // IA
  // ============================================================

  static const String kApiBaseUrl = 'ai_base_url';
  static const String kApiKey = 'ai_api_key';
  static const String kModel = 'ai_model';

  // ============================================================
  // FORUM
  // ============================================================

  static const String kForumUrl = 'forum_url';
  static const String kForumKey = 'forum_key';
  static const String kForumName = 'forum_name';

  // ============================================================
  // UTILISATEUR / RÔLE
  // ============================================================

  static const String kUserRole = 'user_role';

  // ============================================================
  // FORMATEUR
  // ============================================================

  static const String kFormateurName = 'formateur_name';

  static const String kFormateurId = 'formateur_id';

  /// Ancien stockage du code formateur.
  ///
  /// Conservé pour compatibilité.
  /// La validation est effectuée par
  /// FormateurCodeRepository.
  static const String kFormateurCode = 'formateur_code';

  // ============================================================
  // ADMINISTRATEUR
  // ============================================================

  static const String kAdminCode = 'admin_code';

  static const String kDefaultAdminCode = 'ADMIN-BF';

  // ============================================================
  // PARTICIPANT / FORMATION
  // ============================================================

  static const String kParticipantFormateurId = 'participant_formateur_id';

  static const String kParticipantFormateurName = 'participant_formateur_name';

  static const String kParticipantFormationCode = 'participant_formation_code';

  static const String kParticipantFormationStatus =
      'participant_formation_status';

  static const String kParticipantGroupe = 'participant_groupe';

  // ============================================================
  // GÉNÉRIQUE
  // ============================================================

  Future<String?> get(String key) async {
    final db = await AppDatabase.instance.database;

    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );

    if (rows.isEmpty) {
      return null;
    }

    final value = rows.first['value'];

    if (value == null) {
      return null;
    }

    return value.toString();
  }

  Future<void> set(
    String key,
    String value,
  ) async {
    final db = await AppDatabase.instance.database;

    await db.insert(
      'app_settings',
      {
        'key': key,
        'value': value,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> remove(String key) async {
    final db = await AppDatabase.instance.database;

    await db.delete(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
  }

  Future<bool> contains(String key) async {
    return await get(key) != null;
  }

  // ============================================================
  // IA
  // ============================================================

  Future<Map<String, String>> aiConfig() async {
    return {
      'baseUrl': await get(kApiBaseUrl) ?? 'https://api.openai.com/v1',
      'apiKey': await get(kApiKey) ?? '',
      'model': await get(kModel) ?? 'gpt-4o-mini',
    };
  }

  Future<void> saveAiConfig({
    required String baseUrl,
    required String apiKey,
    required String model,
  }) async {
    await set(
      kApiBaseUrl,
      baseUrl.trim(),
    );

    await set(
      kApiKey,
      apiKey.trim(),
    );

    await set(
      kModel,
      model.trim(),
    );
  }

  // ============================================================
  // FORMATEUR
  // ============================================================

  Future<void> saveFormateur({
    required String id,
    required String name,
    String? code,
  }) async {
    await set(
      kFormateurId,
      id.trim(),
    );

    await set(
      kFormateurName,
      name.trim(),
    );

    if (code != null && code.trim().isNotEmpty) {
      await set(
        kFormateurCode,
        code.trim(),
      );
    }
  }

  Future<String?> formateurId() async {
    final value = await get(
      kFormateurId,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String?> formateurName() async {
    final value = await get(
      kFormateurName,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String?> formateurCode() async {
    final value = await get(
      kFormateurCode,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String?> currentFormateurCode() async {
    final current = await get(
      'current_formateur_code',
    );

    if (current != null && current.trim().isNotEmpty) {
      return current.trim();
    }

    return formateurCode();
  }

  Future<void> clearFormateur() async {
    await remove(kFormateurId);
    await remove(kFormateurName);
    await remove(kFormateurCode);
  }

  // ============================================================
  // ADMINISTRATEUR
  // ============================================================

  Future<String> adminCode() async {
    final value = await get(kAdminCode);

    if (value == null || value.trim().isEmpty) {
      return kDefaultAdminCode;
    }

    return value.trim();
  }

  Future<bool> checkAdminCode(
    String input,
  ) async {
    final code = await adminCode();

    return input.trim().toUpperCase() == code.trim().toUpperCase();
  }

  Future<void> setAdminCode(
    String value,
  ) async {
    final code = value.trim();

    if (code.isEmpty) {
      throw ArgumentError(
        'Le code administrateur ne peut pas être vide.',
      );
    }

    await set(
      kAdminCode,
      code,
    );
  }

  // ============================================================
  // PARTICIPANT / FORMATION
  // ============================================================

  Future<void> saveParticipantFormation({
    required String formateurId,
    required String formateurName,
    String? formationCode,
    String status = 'demande',
    String? groupe,
  }) async {
    await set(
      kParticipantFormateurId,
      formateurId.trim(),
    );

    await set(
      kParticipantFormateurName,
      formateurName.trim(),
    );

    if (formationCode != null && formationCode.trim().isNotEmpty) {
      await set(
        kParticipantFormationCode,
        formationCode.trim(),
      );
    } else {
      await remove(
        kParticipantFormationCode,
      );
    }

    await set(
      kParticipantFormationStatus,
      status.trim().toLowerCase(),
    );

    if (groupe != null && groupe.trim().isNotEmpty) {
      await set(
        kParticipantGroupe,
        groupe.trim(),
      );
    } else {
      await remove(
        kParticipantGroupe,
      );
    }
  }

  Future<String?> participantFormateurId() async {
    final value = await get(
      kParticipantFormateurId,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String?> participantFormateurName() async {
    final value = await get(
      kParticipantFormateurName,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String?> participantFormationCode() async {
    final value = await get(
      kParticipantFormationCode,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<String> participantFormationStatus() async {
    return await get(
          kParticipantFormationStatus,
        ) ??
        'aucun';
  }

  Future<String?> participantGroupe() async {
    final value = await get(
      kParticipantGroupe,
    );

    if (value == null || value.trim().isEmpty) {
      return null;
    }

    return value.trim();
  }

  Future<bool> isParticipantInFormation() async {
    final formateurId = await participantFormateurId();

    final status = await participantFormationStatus();

    if (formateurId == null) {
      return false;
    }

    return status == 'demande' || status == 'accepte' || status == 'actif';
  }

  Future<bool> isParticipantActive() async {
    final formateurId = await participantFormateurId();

    final status = await participantFormationStatus();

    return formateurId != null && status == 'actif';
  }

  Future<void> setParticipantFormationStatus(
    String status,
  ) async {
    final normalized = status.trim().toLowerCase();

    const allowed = <String>{
      'aucun',
      'demande',
      'accepte',
      'refuse',
      'actif',
      'suspendu',
      'quitte',
    };

    if (!allowed.contains(normalized)) {
      throw ArgumentError(
        'Statut de formation invalide : $status',
      );
    }

    await set(
      kParticipantFormationStatus,
      normalized,
    );
  }

  Future<void> setParticipantGroupe(
    String? groupe,
  ) async {
    if (groupe == null || groupe.trim().isEmpty) {
      await remove(
        kParticipantGroupe,
      );
      return;
    }

    await set(
      kParticipantGroupe,
      groupe.trim(),
    );
  }

  Future<void> clearParticipantFormation() async {
    await remove(
      kParticipantFormateurId,
    );

    await remove(
      kParticipantFormateurName,
    );

    await remove(
      kParticipantFormationCode,
    );

    await remove(
      kParticipantFormationStatus,
    );

    await remove(
      kParticipantGroupe,
    );
  }

  // ============================================================
  // FORUM
  // ============================================================

  Future<Map<String, String>> forumConfig() async {
    return {
      'url': await get(kForumUrl) ?? '',
      'key': await get(kForumKey) ?? '',
      'name': await get(kForumName) ?? '',
    };
  }

  Future<void> saveForumConfig({
    required String url,
    required String key,
    required String name,
  }) async {
    await set(
      kForumUrl,
      url.trim(),
    );

    await set(
      kForumKey,
      key.trim(),
    );

    await set(
      kForumName,
      name.trim(),
    );
  }

  // ============================================================
  // GROUPES DU FORUM
  // ============================================================

  Future<List<Map<String, dynamic>>> myGroups() async {
    final raw = await get(
      'forum_my_groups',
    );

    if (raw == null || raw.trim().isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List) {
        return [];
      }

      return decoded
          .whereType<Map>()
          .map(
            (e) => Map<String, dynamic>.from(e),
          )
          .toList();
    } catch (error, stackTrace) {
      logRecoverableError('settings_repository', error, stackTrace);
      return [];
    }
  }

  Future<void> saveGroups(
    List<Map<String, dynamic>> groups,
  ) async {
    await set(
      'forum_my_groups',
      jsonEncode(groups),
    );
  }

  Future<void> removeGroup(
    int id,
  ) async {
    final groups = await myGroups();

    groups.removeWhere(
      (e) {
        final value = e['id'];

        if (value is num) {
          return value.toInt() == id;
        }

        return value?.toString() == id.toString();
      },
    );

    await saveGroups(groups);
  }

  // ============================================================
  // RÔLE
  // ============================================================

  Future<String?> userRole() async {
    return await get(kUserRole);
  }

  Future<void> setUserRole(
    String role,
  ) async {
    await set(
      kUserRole,
      role.trim(),
    );
  }

  // ============================================================
  // SESSION PROFESSIONNELLE
  // ============================================================

  /// Nettoie uniquement la session professionnelle.
  ///
  /// ATTENTION :
  /// Le profil candidat n'est PAS supprimé.
  Future<void> clearProfessionalSession() async {
    await set(
      kUserRole,
      'candidat',
    );

    await clearFormateur();

    // On ne supprime PAS les données de formation
    // du participant, car un candidat peut être inscrit
    // à une formation même après avoir quitté l'espace pro.
  }
}
