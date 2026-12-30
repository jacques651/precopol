import 'package:flutter/foundation.dart';

import '../data/repositories/settings_repository.dart';
import '../data/repositories/user_repository.dart';
import '../models/app_user.dart';
import '../models/enums.dart';
import '../utils/app_logger.dart';

/// État global de l'application.
///
/// Gère :
/// - le profil candidat ;
/// - le rôle courant : candidat / formateur / administrateur ;
/// - le cycle et le type de concours ;
/// - la session professionnelle ;
/// - le nom du formateur ;
/// - le rattachement éventuel à une formation.
///
/// IMPORTANT :
/// Entrer dans l'espace Formateur/Admin ne supprime jamais
/// le profil candidat ni ses données d'entraînement.
class AppState extends ChangeNotifier {
  final UserRepository _users = UserRepository();
  final SettingsRepository _settings = SettingsRepository();

  AppUser? _user;

  UserRole _role = UserRole.candidat;

  String _formateurName = '';

  bool _loading = true;

  // ============================================================
  // GETTERS
  // ============================================================

  AppUser? get user => _user;

  UserRole get role => _role;

  bool get isFormateur => _role == UserRole.formateur;

  bool get isAdmin => _role == UserRole.admin;

  bool get isCandidat => _role == UserRole.candidat;

  String get formateurName => _formateurName;

  bool get loading => _loading;

  bool get hasProfile => _user != null;

  Cycle? get cycle => _user?.cycle;

  ConcoursType? get concoursType => _user?.concoursType;

  /// Nom affiché dans l'application.
  ///
  /// En mode formateur :
  ///   nom du formateur.
  ///
  /// En mode candidat :
  ///   nom du candidat.
  ///
  /// En mode administrateur :
  ///   nom du profil candidat s'il existe.
  String? get userName {
    if (isFormateur) {
      final name = _formateurName.trim();

      if (name.isNotEmpty) {
        return name;
      }

      return 'Formateur';
    }

    return _user?.name;
  }

  // ============================================================
  // INITIALISATION
  // ============================================================

  /// Charge le profil et la session sauvegardés localement.
  Future<void> load() async {
    _loading = true;
    notifyListeners();

    try {
      _user = await _users.currentUser();

      final storedRole = await _settings.get(SettingsRepository.kUserRole);

      _role = UserRoleX.fromCode(storedRole);

      _formateurName = (await _settings.get(
                SettingsRepository.kFormateurName,
              ) ??
              '')
          .trim();

      // ----------------------------------------------------------
      // Sécurité
      // ----------------------------------------------------------
      //
      // Si le rôle est formateur mais qu'aucun nom n'est enregistré,
      // on conserve le rôle. Cela permet notamment aux anciennes
      // sessions d'être récupérées correctement.
      //
      // Si aucun profil candidat n'existe, le mode candidat reste
      // possible mais l'application pourra afficher l'onboarding.
      //

      if (_role == UserRole.formateur && _formateurName.isEmpty) {
        _formateurName = (await _settings.formateurName() ?? '').trim();
      }
    } catch (error, stackTrace) {
      logRecoverableError('app_state', error, stackTrace);
      // En cas d'échec, on repart sur un état sûr.
      _user = null;
      _role = UserRole.candidat;
      _formateurName = '';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // PROFIL CANDIDAT
  // ============================================================

  /// Sélectionne uniquement le cycle.
  ///
  /// Le type de concours existant est conservé.
  Future<void> selectCycle(Cycle cycle) async {
    final type = _user?.concoursType ?? ConcoursType.professionnel;

    _user = await _users.saveProfile(
      cycle,
      type,
    );

    notifyListeners();
  }

  /// Modifie le type et le cycle du concours.
  ///
  /// Cette opération repasse explicitement en mode candidat.
  /// Elle ne doit jamais transformer un candidat en formateur.
  Future<void> setProfile(Cycle cycle, ConcoursType type,
      {String? name}) async {
    // Sécurisation de la combinaison.
    var validCycle = cycle;

    if (!type.corps.contains(validCycle)) {
      validCycle = type.corps.first;
    }

    _user = await _users.saveProfile(
      validCycle,
      type,
      name: name ?? _user?.name ?? 'Candidat',
    );

    _role = UserRole.candidat;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.candidat.code,
    );

    notifyListeners();
  }

  // ============================================================
  // ESPACE FORMATEUR
  // ============================================================

  /// Active l'espace Formateur.
  ///
  /// Le profil candidat reste intact.
  Future<void> enterFormateur({
    String name = '',
    String code = '',
  }) async {
    final cleanName = name.trim();
    final cleanCode = code.trim();

    _role = UserRole.formateur;

    // Nouvelle session : on remplace toujours le nom (même vide) pour ne pas
    // conserver l'identité d'un formateur précédent.
    _formateurName = cleanName;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.formateur.code,
    );

    await _settings.set(
      SettingsRepository.kFormateurName,
      _formateurName,
    );

    // Identité de l'espace formateur = le CODE utilisé pour se connecter.
    // C'est cette clé que FormationScreen lit pour filtrer les formations,
    // participants et paiements. Chaque code = son propre espace.
    if (cleanCode.isNotEmpty) {
      await _settings.set(
        SettingsRepository.kFormateurCode,
        cleanCode,
      );
      await _settings.set(
        'current_formateur_code',
        cleanCode,
      );
    }

    notifyListeners();
  }

  /// Active l'espace Administrateur.
  ///
  /// Le profil candidat et le nom du formateur sont conservés.
  Future<void> enterAdmin() async {
    _role = UserRole.admin;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.admin.code,
    );

    notifyListeners();
  }

  // ============================================================
  // RETOUR CANDIDAT
  // ============================================================

  /// Revient à l'espace candidat sans supprimer le profil.
  Future<void> switchToCandidat() async {
    _role = UserRole.candidat;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.candidat.code,
    );

    notifyListeners();
  }

  /// Alias historique.
  Future<void> exitFormateur() async {
    await switchToCandidat();
  }

  // ============================================================
  // SESSION FORMATEUR
  // ============================================================

  /// Met à jour le nom du formateur actuellement connecté.
  Future<void> setFormateurName(String name) async {
    _formateurName = name.trim();

    await _settings.set(
      SettingsRepository.kFormateurName,
      _formateurName,
    );

    notifyListeners();
  }

  // ============================================================
  // DÉCONNEXION
  // ============================================================

  /// Déconnexion complète.
  ///
  /// SUPPRIME :
  /// - le profil candidat ;
  /// - la session professionnelle ;
  /// - les informations de rôle.
  ///
  /// Les données d'entraînement restent dans la base si
  /// UserRepository.clear() est conçu pour ne supprimer que
  /// l'identité utilisateur.
  Future<void> logout() async {
    await _users.clear();

    _user = null;
    _role = UserRole.candidat;
    _formateurName = '';

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.candidat.code,
    );

    await _settings.set(
      SettingsRepository.kFormateurName,
      '',
    );

    notifyListeners();
  }

  // ============================================================
  // NETTOYAGE SESSION PRO
  // ============================================================

  /// Quitte complètement la session professionnelle.
  ///
  /// Le profil candidat est conservé.
  Future<void> clearProfessionalSession() async {
    await _settings.clearProfessionalSession();

    _role = UserRole.candidat;
    _formateurName = '';

    notifyListeners();
  }
}
