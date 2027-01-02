import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/admin_account.dart';
import '../data/content_sync.dart';
import '../data/local_sharing.dart';
import '../data/premium_access.dart';
import '../data/repositories/premium_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/user_repository.dart';
import '../models/account.dart';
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
  AppState({AdminAccount? admin}) : _admin = admin ?? AdminAccount();

  final AdminAccount _admin;
  final UserRepository _users = UserRepository();
  final SettingsRepository _settings = SettingsRepository();

  /// Compte auquel appartient le profil de l'appareil.
  static const _kAccountId = 'account_id';

  /// Profil modifié sans réseau, à envoyer au serveur.
  static const _kProfileDirty = 'account_profile_dirty';

  AccountService? get _service => AccountService.instance;

  Account? _account;

  AppUser? _user;

  UserRole _role = UserRole.candidat;

  String _formateurName = '';

  bool _loading = true;

  bool _atEntrance = true;

  @override
  void notifyListeners() {
    // Avant les écrans, qui relisent alors leurs contenus.
    PremiumAccess.role = _role;
    super.notifyListeners();
  }

  // ============================================================
  // GETTERS
  // ============================================================

  AppUser? get user => _user;

  /// Compte en ligne, ou null si la personne utilise l'application sans compte.
  Account? get account => _account;

  /// Un serveur est configuré : les droits viennent du compte, plus des codes.
  bool get hasServer => _service != null;

  UserRole get role => _role;

  bool get isFormateur => _role == UserRole.formateur;

  bool get isAdmin => _role == UserRole.admin;

  bool get isCandidat => _role == UserRole.candidat;

  String get formateurName => _formateurName;

  bool get loading => _loading;

  bool get hasProfile => _user != null;

  /// L'espace public est la première page à chaque ouverture, même pour une
  /// personne déjà inscrite.
  bool get atEntrance => _atEntrance;

  /// Revient à l'espace public. Le profil et l'espace ouvert sont conservés.
  void openEntrance() {
    _atEntrance = true;
    // Sans serveur, quitter l'espace administrateur le referme.
    if (!hasServer && _role == UserRole.admin) _role = UserRole.candidat;
    notifyListeners();
  }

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

      if (hasServer) {
        _account = await _service!.cached();
        if (!_canUse(_role)) _role = UserRole.candidat;
      } else if (_role == UserRole.admin) {
        // Le mot de passe est demandé à chaque ouverture.
        _role = UserRole.candidat;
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
  // COMPTE EN LIGNE
  // ============================================================

  /// Avec un serveur, seul le rôle du compte ouvre un espace réservé.
  bool _canUse(UserRole space) =>
      !hasServer ||
      space == UserRole.candidat ||
      _account?.role == UserRole.admin ||
      _account?.role == space;

  /// Relit le compte sur le serveur. Sans réseau, rien ne change.
  Future<void> refreshAccount() async {
    final service = _service;
    final id = _account?.id;
    if (service == null || id == null) return;
    try {
      var fresh = await service.refresh();
      final user = _user;
      if (fresh != null &&
          user?.id == fresh.id &&
          await _settings.get(_kProfileDirty) == '1') {
        fresh = await service.updateProfile(
          name: user!.name,
          cycle: user.cycle,
          concoursType: user.concoursType,
        );
        await _settings.remove(_kProfileDirty);
      }
      // Déconnexion ou changement de compte pendant l'attente.
      if (_account?.id != id) return;
      if (fresh == null) {
        _account = null;
        await _leaveClosedSpace();
        notifyListeners();
      } else {
        await useAccount(fresh);
      }
    } on AccountException {
      // Hors ligne : le dernier compte connu reste utilisé.
    } catch (error, stackTrace) {
      logRecoverableError('app_state', error, stackTrace);
    }
  }

  /// Reçoit les contenus publiés, avec ou sans compte.
  Future<void> syncContents() async {
    try {
      await PremiumRepository().refresh();
    } on AccountException {
      // Hors ligne : la dernière situation connue reste valable.
    } catch (error, stackTrace) {
      logRecoverableError('app_state', error, stackTrace);
    }
    await ContentSync.instance.pull(isAdmin: _account?.role == UserRole.admin);
  }

  /// Rattache l'appareil au compte qui vient d'être ouvert ou relu.
  /// [enter] ouvre aussi l'espace : après une connexion, pas en arrière-plan.
  Future<void> useAccount(Account account, {bool enter = false}) async {
    if (enter) _atEntrance = false;
    _user = await _users.adopt(
      account,
      previousAccountId: await _settings.get(_kAccountId),
    );
    await _settings.set(_kAccountId, account.id);
    _account = account;
    await _leaveClosedSpace();
    notifyListeners();
  }

  Future<void> _leaveClosedSpace() async {
    if (_canUse(_role)) return;
    _role = UserRole.candidat;
    await _settings.set(SettingsRepository.kUserRole, _role.code);
  }

  Future<void> _pushProfile() async {
    final service = _service;
    final user = _user;
    final account = _account;
    if (service == null || user == null || account == null) return;
    await _settings.set(_kProfileDirty, '1');
    try {
      final updated = await service.updateProfile(
        name: user.name,
        cycle: user.cycle,
        concoursType: user.concoursType,
      );
      // Un changement plus récent sera envoyé par son propre appel.
      if (!identical(_user, user) || _account?.id != account.id) return;
      _account = updated;
      await _settings.remove(_kProfileDirty);
    } on AccountException {
      // Sera renvoyé au prochain démarrage avec Internet.
    } catch (error, stackTrace) {
      logRecoverableError('app_state', error, stackTrace);
    }
  }

  /// Supprime le compte sur le serveur, puis ses données sur l'appareil.
  Future<void> deleteAccount() async {
    final id = _account?.id;
    if (id == null) return;
    await _service!.deleteAccount();
    await _users.erase(id);
    _account = null;
    await logout();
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
    unawaited(_pushProfile());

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
    _atEntrance = false;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.candidat.code,
    );
    unawaited(_pushProfile());

    notifyListeners();
  }

  // ============================================================
  // ESPACE FORMATEUR
  // ============================================================

  /// Active l'espace Formateur.
  ///
  /// Le profil candidat reste intact.
  ///
  /// Renvoie false si le compte n'en a pas le droit.
  Future<bool> enterFormateur({
    String name = '',
    String code = '',
  }) async {
    if (!_canUse(UserRole.formateur)) await refreshAccount();
    if (!_canUse(UserRole.formateur)) return false;

    final account = _account;
    final cleanName = (account?.trainerName ?? name).trim();
    final cleanCode = (account?.id ?? code).trim();

    _role = UserRole.formateur;
    _atEntrance = false;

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
    if (kPublicTest) await LocalSharing().openTrainerSpace();

    notifyListeners();
    return true;
  }

  /// Active l'espace Administrateur.
  ///
  /// Le profil candidat et le nom du formateur sont conservés.
  ///
  /// Renvoie false si le compte n'en a pas le droit.
  /// Renvoie false si l'accès est refusé. Avec un serveur, le rôle du compte
  /// suffit ; sans serveur, il faut l'identifiant et le mot de passe.
  Future<bool> enterAdmin({
    String identifier = '',
    String password = '',
  }) async {
    if (!_canUse(UserRole.admin)) return false;
    if (!hasServer && !await _admin.check(identifier, password)) return false;
    _role = UserRole.admin;
    _atEntrance = false;

    await _settings.set(
      SettingsRepository.kUserRole,
      UserRole.admin.code,
    );

    notifyListeners();
    return true;
  }

  // ============================================================
  // RETOUR CANDIDAT
  // ============================================================

  /// Revient à l'espace candidat sans supprimer le profil.
  Future<void> switchToCandidat() async {
    _role = UserRole.candidat;
    _atEntrance = false;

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
  /// Avec un compte, le serveur garde le nom : une coupure est signalée.
  Future<void> setFormateurName(String name) async {
    if (_account != null) _account = await _service!.updateCenterName(name);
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
    if (_account != null) await _service?.signOut();
    _account = null;
    await _settings.remove(_kAccountId);
    await _settings.remove(_kProfileDirty);

    await _users.clear();

    _user = null;
    _atEntrance = true;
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
