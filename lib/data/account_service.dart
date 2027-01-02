import 'dart:async';
import 'dart:convert';
import 'dart:io' show Directory;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

import '../config/server_config.dart';
import '../models/account.dart';
import '../models/admin_dashboard.dart';
import '../models/forum_post.dart';
import '../models/enums.dart';
import '../models/open_training.dart';
import '../models/ad.dart';
import '../models/admin_question.dart';
import '../models/shared_content.dart';
import '../models/trainer_card.dart';
import '../models/tariff.dart';
import '../models/trainer_terms.dart';
import '../models/training_document.dart';
import '../utils/app_logger.dart';
import 'library_service.dart';
import 'server_library.dart';
import 'sharing_service.dart';

/// Erreur à afficher telle quelle à l'utilisateur.
class AccountException implements Exception {
  const AccountException(this.message, {this.offline = false});

  final String message;

  /// Le serveur n'a pas pu être joint : l'action peut être retentée.
  final bool offline;

  @override
  String toString() => message;
}

typedef TrainingRows = ({
  List<Map<String, dynamic>> sessions,
  List<Map<String, dynamic>> enrollments,
  List<Map<String, dynamic>> payments,
});

typedef AiAllowance = ({bool enabled, int used, int limit});

/// Demandes par jour : par candidat, par formateur ou administrateur, et pour
/// toute la plateforme.
typedef AiLimits = ({bool enabled, int candidate, int staff, int total});

/// Page où le candidat paie, préparée par le serveur.
typedef PaymentPage = ({String id, Uri url, int amount});

/// Comptes en ligne et droits d'accès.
abstract class AccountService implements SharingService {
  /// Null tant qu'aucun serveur n'est configuré : tout reste sur l'appareil.
  static AccountService? instance = ServerConfig.isConfigured
      ? SupabaseAccountService(ServerConfig.url, ServerConfig.publicKey)
      : null;

  /// Rubriques, dossiers et fichiers partagés entre les espaces.
  LibraryService get library;

  /// Dernier compte connu, sans réseau. Null si personne n'est connecté.
  Future<Account?> cached();

  /// Relit le compte sur le serveur. Null si la session n'est plus valable.
  Future<Account?> refresh();

  /// Null si l'adresse doit d'abord être confirmée par un code.
  Future<Account?> signUp({
    required String email,
    required String password,
    required String name,
    required Cycle cycle,
    required ConcoursType concoursType,
  });
  Future<Account> confirmEmail({required String email, required String code});
  Future<Account> signIn({required String email, required String password});
  Future<void> sendResetCode(String email);
  Future<Account> resetPassword({
    required String email,
    required String code,
    required String password,
  });

  /// Change le mot de passe du compte ouvert, après vérification de l'actuel.
  Future<void> changePassword({required String current, required String next});
  Future<Account> updateProfile({
    required String name,
    required Cycle cycle,
    required ConcoursType concoursType,
  });

  /// Nom du centre affiché aux candidats. Réservé aux formateurs.
  Future<Account> updateCenterName(String name);
  Future<void> signOut();
  Future<void> deleteAccount();

  Future<void> requestTrainerAccess(TrainerCard card);
  Future<TrainerRequest?> latestTrainerRequest();
  Future<List<TrainerRequest>> pendingTrainerRequests();
  Future<void> reviewTrainerRequest(String id, {required bool approved});
  Future<List<Account>> trainers();

  /// Nombre de comptes lus à la fois.
  static const accountPageSize = 50;

  /// Comptes candidats, par nom. Réservé à l'administrateur.
  Future<List<Account>> candidates({String search = '', int offset = 0});
  Future<void> revokeTrainer(String userId);

  /// Chiffres de la plateforme. Réservé à l'administrateur.
  Future<AdminDashboard> adminDashboard();

  /// Contenus publiés après [version], du plus ancien au plus récent.
  /// Accessible sans compte.
  Future<List<SharedContent>> contentsAfter(int version, {required int limit});
  Future<void> publishContents(List<SharedContent> contents);

  /// Parties réservées de ces contenus. Vide sans abonnement Premium.
  Future<Map<String, Map<String, Object?>>> premiumContents(List<String> keys);

  /// Sessions, demandes et paiements que ce compte a le droit de voir.
  Future<TrainingRows> trainings();

  /// Renvoie l'identifiant de la session, dont le serveur choisit le code.
  Future<String> createTrainingSession({
    required String name,
    required String concoursType,
    String? cycle,
    double feeAmount = 0,
  });
  Future<void> setTrainingSessionStatus(String sessionId, String status);
  Future<void> requestTraining(String code);

  /// Remplace le centre, les dates, la prochaine séance et l'annonce.
  Future<void> setTrainingDetails(
      String sessionId, Map<String, Object?> details);

  /// Formations annoncées pour le concours du compte.
  Future<List<OpenTraining>> openTrainings();
  Future<void> requestOpenTraining(String sessionId);

  /// Ajoute ou remplace un paiement tenu par le formateur.
  Future<void> saveTrainingPayment(Map<String, Object?> payment);
  Future<void> deleteTrainingPayment(String id);

  @override
  Future<List<TrainingDocument>> trainingDocuments(String sessionId);
  @override
  Future<void> addTrainingDocument(TrainingDocument document, Uint8List bytes);
  @override
  Future<Uint8List> readTrainingDocument(TrainingDocument document);
  @override
  Future<void> deleteTrainingDocument(TrainingDocument document);
  Future<void> cancelTraining(String enrollmentId);
  Future<void> reviewTraining(String enrollmentId,
      {required bool approved, required bool opensAccess});
  Future<void> setTrainingAccess(String enrollmentId,
      {required bool opensAccess});

  /// Carnet de révision du compte, ou null avant le premier envoi.
  Future<({int version, Map<String, Object?> log})?> studyLog();

  /// Remplace la version [seen] du carnet. Renvoie la nouvelle version, ou 0
  /// si un autre appareil a écrit entre-temps.
  Future<int> saveStudyLog(int seen, Map<String, Object?> log);

  Future<List<Map<String, dynamic>>> premiumPlans();

  /// Demandes et abonnements de ce compte.
  Future<List<Map<String, dynamic>>> myPremium();
  Future<List<Map<String, dynamic>>> pendingPremiumRequests();
  Future<void> createPremiumPlan(Tariff tariff, PlanAudience audience);
  Future<void> updatePremiumPlan(String id, Tariff tariff);
  Future<void> deletePremiumPlan(String id);
  Future<void> setPremiumPlanActive(String id, {required bool active});
  Future<void> requestPremium(String planId);
  Future<void> cancelPremiumRequest(PlanAudience audience);
  Future<void> reviewPremium(String id, {required bool approved});

  /// Paiement en ligne du Premium, ouvert ou non par l'administrateur.
  Future<bool> paymentsOpen();
  Future<void> savePaymentsOpen(bool open);

  /// Numéros sur lesquels payer le Premium, affichés par l'administrateur.
  Future<Map<String, dynamic>> premiumPaymentInfo();
  Future<void> savePremiumPaymentInfo(PremiumPaymentInfo info);

  /// Référence du paiement, sur la demande en attente de ce compte.
  Future<void> setPremiumReference(String reference, PlanAudience audience);

  /// Essai et abonnement du formateur connecté, ou null pour un autre compte.
  Future<TrainerAccess?> myTrainerAccess();

  /// Jours d'essai offerts à un formateur après sa validation.
  Future<int> trainerTrialDays();
  Future<void> saveTrainerTrialDays(int days);

  /// Prépare le paiement d'une offre, au prix connu du serveur.
  Future<PaymentPage> startPayment(String planId);

  /// Demande au serveur de relire les paiements en cours chez le prestataire.
  Future<void> checkPayments();

  /// Derniers paiements de ce compte, ou de tous pour l'administrateur.
  Future<List<Map<String, dynamic>>> premiumPayments({required bool mine});

  /// Nombre de sujets lus à la fois.
  static const forumPageSize = 30;

  /// Sujets du forum général, du plus récent au plus ancien.
  @override
  Future<List<ForumPost>> forumTopics({DateTime? before});
  @override
  Future<List<ForumPost>> forumReplies(String topicId);

  /// Derniers messages d'une session, du plus récent au plus ancien.
  @override
  Future<List<ForumPost>> sessionMessages(String sessionId);

  /// Sujet ([title]), réponse ([parentId]) ou message de session.
  @override
  Future<void> createForumPost(
      {required String body,
      String? title,
      String? sessionId,
      String? parentId});
  @override
  Future<void> deleteForumPost(String id);
  @override
  Future<void> reportForumPost(String id);

  /// Messages signalés que ce compte peut modérer.
  @override
  Future<List<ForumPost>> reportedForumPosts();
  @override
  Future<void> keepForumPost(String id);

  /// Annonces à montrer aux candidats, les plus récentes d'abord.
  Future<List<Ad>> publishedAds({required int limit});

  /// Annonces de ce compte, ou de tous les formateurs pour l'administrateur.
  Future<List<Ad>> managedAds({required bool mine});

  /// Ajoute l'annonce, ou la modifie si elle a déjà un numéro.
  Future<void> saveAd(Ad ad);
  Future<void> deleteAd(String id);
  Future<void> reviewAd(String id, {required bool approved});

  /// Envoie les totaux de cet appareil et renvoie ceux des autres.
  Future<List<Map<String, dynamic>>> syncProgress(
      String deviceId, List<Map<String, Object?>> totals);

  /// Interroge l'IA à travers le serveur, qui garde la clé et compte la
  /// demande. [user] est un texte, ou une liste de textes et d'images.
  Future<String> askAssistant(
      {required String system, required Object user, required int maxTokens});

  /// Questions déjà posées aujourd'hui par ce compte, et sa limite.
  Future<AiAllowance> aiAllowance();

  /// Limites de l'assistant. Réservé à l'administrateur.
  Future<AiLimits> aiLimits();
  Future<void> saveAiLimits(AiLimits limits);
}

class SupabaseAccountService implements AccountService {
  SupabaseAccountService(String url, String publicKey,
      {http.Client? client, Future<Directory> Function()? libraryFolder})
      : _libraryFolder = libraryFolder,
        _client = SupabaseClient(
          url,
          publicKey,
          httpClient: client,
          // Les codes reçus par e-mail sont saisis dans l'application : pas de
          // lien à ouvrir, donc pas de PKCE.
          authOptions:
              const AuthClientOptions(authFlowType: AuthFlowType.implicit),
        ) {
    _client.auth.onAuthStateChange.listen(
      (state) => _pendingSave = _pendingSave
          .then((_) => _saveSession(state.event, state.session))
          .catchError((Object error, StackTrace stackTrace) =>
              logRecoverableError('account_service', error, stackTrace)),
      // Coupure réseau pendant le renouvellement : la session est gardée.
      onError: (Object error) {},
    );
  }

  static const _sessionKey = 'compte_session';
  static const _accountKey = 'compte_profil';
  static const _timeout = Duration(seconds: 20);

  final SupabaseClient _client;
  Future<void> _pendingSave = Future<void>.value();

  @override
  late final LibraryService library =
      ServerLibrary(_client, _run, cached, folder: _libraryFolder);
  final Future<Directory> Function()? _libraryFolder;

  Future<void> _saveSession(AuthChangeEvent event, Session? session) async {
    final prefs = await SharedPreferences.getInstance();
    if (session != null) {
      await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    } else if (event == AuthChangeEvent.signedOut) {
      await prefs.remove(_sessionKey);
      await prefs.remove(_accountKey);
    }
  }

  @override
  Future<Account?> cached() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_accountKey);
    if (raw == null || !prefs.containsKey(_sessionKey)) return null;
    try {
      return Account.fromMap(jsonDecode(raw) as Map<String, dynamic>);
    } catch (error, stackTrace) {
      logRecoverableError('account_service', error, stackTrace);
      return null;
    }
  }

  @override
  Future<Account?> refresh() async {
    if (_client.auth.currentSession == null) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionKey);
      if (raw == null) return null;
      try {
        await _run(() => _client.auth.recoverSession(raw));
      } on AccountException catch (error) {
        if (error.offline) rethrow;
        await _forget();
        return null;
      }
    }
    final account = await _fetchAccount();
    // Compte supprimé entre-temps.
    if (account == null) await signOut();
    return account;
  }

  /// Oublie la session de cet appareil.
  Future<void> _forget() async {
    await _pendingSave;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    await prefs.remove(_accountKey);
  }

  Future<Account> _loadAccount() async {
    final account = await _fetchAccount();
    if (account == null) {
      throw const AccountException('Ce compte n\'existe plus.');
    }
    return account;
  }

  Future<Account?> _fetchAccount() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final row = await _run(() =>
        _client.from('profiles').select().eq('id', user.id).maybeSingle());
    if (row == null) return null;
    final account = Account.fromMap(row, email: user.email);
    await _pendingSave;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accountKey, jsonEncode(account.toMap()));
    return account;
  }

  @override
  Future<Account?> signUp({
    required String email,
    required String password,
    required String name,
    required Cycle cycle,
    required ConcoursType concoursType,
  }) async {
    final response = await _run(() => _client.auth.signUp(
          email: email.trim(),
          password: password,
          data: {
            'name': name.trim(),
            'cycle': cycle.code,
            'concours_type': concoursType.code,
          },
        ));
    return response.session == null ? null : _loadAccount();
  }

  @override
  Future<Account> confirmEmail({
    required String email,
    required String code,
  }) async {
    await _run(() => _client.auth.verifyOTP(
        email: email.trim(), token: code.trim(), type: OtpType.signup));
    return _loadAccount();
  }

  @override
  Future<Account> signIn({
    required String email,
    required String password,
  }) async {
    await _run(() => _client.auth
        .signInWithPassword(email: email.trim(), password: password));
    return _loadAccount();
  }

  @override
  Future<void> sendResetCode(String email) =>
      _run(() => _client.auth.resetPasswordForEmail(email.trim()));

  @override
  Future<Account> resetPassword({
    required String email,
    required String code,
    required String password,
  }) async {
    await _run(() => _client.auth.verifyOTP(
        email: email.trim(), token: code.trim(), type: OtpType.recovery));
    await _run(
        () => _client.auth.updateUser(UserAttributes(password: password)));
    return _loadAccount();
  }

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    final email = _client.auth.currentUser?.email;
    if (email == null) {
      throw const AccountException('Reconnectez-vous.', offline: true);
    }
    try {
      await _run(() =>
          _client.auth.signInWithPassword(email: email, password: current));
    } on AccountException catch (error) {
      if (error.message != _wrongLogin) rethrow;
      throw const AccountException('Le mot de passe actuel est incorrect.');
    }
    await _run(() => _client.auth.updateUser(UserAttributes(password: next)));
  }

  @override
  Future<Account> updateProfile({
    required String name,
    required Cycle cycle,
    required ConcoursType concoursType,
  }) async {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const AccountException('Reconnectez-vous.', offline: true);
    }
    await _run(() => _client.from('profiles').update({
          'name': name.trim(),
          'cycle': cycle.code,
          'concours_type': concoursType.code,
        }).eq('id', id));
    return _loadAccount();
  }

  @override
  Future<Account> updateCenterName(String name) async {
    await _run(() => _client
        .rpc<void>('set_my_center_name', params: {'center_name': name.trim()}));
    return _loadAccount();
  }

  @override
  Future<void> signOut() async {
    try {
      await _run(() => _client.auth.signOut());
    } on AccountException {
      // Hors ligne : la session de cet appareil est tout de même effacée.
    }
    await _forget();
  }

  @override
  Future<void> deleteAccount() async {
    await _run(() => _client.rpc<void>('delete_my_account', params: const {}));
    await signOut();
  }

  @override
  Future<void> requestTrainerAccess(TrainerCard card) =>
      _run(() => _client.from('trainer_applications').insert({
            ...card.details(),
            'display_name': card.name.trim(),
            'experience': card.experience.trim(),
          }));

  Future<List<Map<String, dynamic>>> _rows(String function) async =>
      (await _run(() => _client.rpc<List<dynamic>>(function)))
          .cast<Map<String, dynamic>>();

  @override
  Future<List<TrainerCard>> publicTrainers() async =>
      (await _rows('public_trainers')).map(TrainerCard.fromMap).toList();

  @override
  Future<TrainerCard?> myTrainerCard() async =>
      (await _rows('my_trainer_card')).map(TrainerCard.fromMap).firstOrNull;

  @override
  Future<void> saveTrainerCard(TrainerCard card) => _run(() => _client
      .rpc<void>('save_my_trainer_card', params: {'card': card.details()}));

  @override
  Future<void> requestTrainerLink(String trainerId, {String message = ''}) =>
      _run(() => _client.rpc<String>('request_trainer_link', params: {
            'target_trainer': trainerId,
            'link_message': message.trim(),
          }));

  @override
  Future<List<TrainerLink>> myTrainers() async =>
      (await _rows('my_trainers')).map(TrainerLink.fromMap).toList();

  @override
  Future<List<TrainerLink>> myMembers() async =>
      (await _rows('my_members')).map(TrainerLink.fromMap).toList();

  @override
  Future<void> reviewTrainerLink(String id, {required bool approved}) =>
      _run(() => _client.rpc<void>('review_trainer_link',
          params: {'target_link': id, 'approved': approved}));

  @override
  Future<void> endTrainerLink(String id) => _run(
      () => _client.rpc<void>('end_trainer_link', params: {'target_link': id}));

  Future<TrainerTerms?> _terms(String target, String id) async =>
      (await _run(() => _client
              .rpc<List<dynamic>>('trainer_terms', params: {target: id})))
          .cast<Map<String, dynamic>>()
          .map(TrainerTerms.fromMap)
          .firstOrNull;

  @override
  Future<TrainerTerms?> trainerTerms(String trainerId) =>
      _terms('target_trainer', trainerId);

  @override
  Future<TrainerTerms?> trainingTerms(String sessionId) =>
      _terms('target_session', sessionId);

  @override
  Future<TrainerTerms> myTrainerTerms() async {
    final id = _client.auth.currentUser?.id;
    return (id == null ? null : await trainerTerms(id)) ?? const TrainerTerms();
  }

  @override
  Future<void> saveTrainerTerms(TrainerTerms terms) =>
      _run(() => _client.rpc<void>('save_my_trainer_terms', params: {
            'new_conditions': terms.conditions.trim(),
            'new_methods': [for (final m in terms.methods) m.toMap()],
          }));

  @override
  Future<void> saveTrainerPrices(List<Tariff> prices) =>
      _run(() => _client.rpc<void>('save_my_trainer_prices', params: {
            'new_prices': [for (final price in prices) price.toMap()],
          }));

  @override
  Future<List<AdminQuestion>> myAdminQuestions() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return const [];
    final rows = await _run(() => _client
        .from('admin_questions')
        .select()
        .eq('user_id', id)
        .order('asked_at', ascending: false)
        .limit(200));
    return rows.map(AdminQuestion.fromMap).toList();
  }

  @override
  Future<void> askAdmin({required String title, required String question}) =>
      _run(() => _client.rpc<String>('ask_admin',
          params: {'question_title': title, 'question_text': question}));

  @override
  Future<void> seeAdminAnswers() =>
      _run(() => _client.rpc<void>('see_admin_answers', params: const {}));

  @override
  Future<List<AdminQuestion>> adminQuestions() async {
    final rows = await _run(() => _client
        .from('admin_questions')
        .select()
        .order('answered_at', ascending: false, nullsFirst: true)
        .order('asked_at', ascending: true)
        .limit(200));
    return rows.map(AdminQuestion.fromMap).toList();
  }

  @override
  Future<void> answerAdminQuestion(String id, String answer) =>
      _run(() => _client.rpc<void>('answer_admin_question',
          params: {'target_question': id, 'answer_text': answer}));

  @override
  Future<void> deleteAdminQuestion(String id) =>
      _run(() => _client.from('admin_questions').delete().eq('id', id));

  @override
  Future<TrainerRequest?> latestTrainerRequest() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return null;
    final row = await _run(() => _client
        .from('trainer_applications')
        .select()
        .eq('user_id', id)
        .order('requested_at', ascending: false)
        .limit(1)
        .maybeSingle());
    return row == null ? null : TrainerRequest.fromMap(row);
  }

  @override
  Future<List<TrainerRequest>> pendingTrainerRequests() async {
    final rows = await _run(() => _client
        .from('trainer_applications')
        .select('*, profiles!trainer_applications_user_id_fkey(name)')
        .eq('status', 'PENDING')
        .order('requested_at', ascending: true));
    return [
      for (final row in rows)
        TrainerRequest.fromMap({
          ...row,
          'candidate_name': (row['profiles'] as Map?)?['name'],
        }),
    ];
  }

  @override
  Future<void> reviewTrainerRequest(String id, {required bool approved}) =>
      _run(() => _client.rpc<void>('review_trainer_application',
          params: {'application_id': id, 'approved': approved}));

  @override
  Future<List<Account>> trainers() async {
    final rows = await _run(() => _client
        .from('profiles')
        .select()
        .eq('role', UserRole.formateur.code)
        .order('trainer_name', ascending: true));
    return rows.map(Account.fromMap).toList();
  }

  @override
  Future<List<Account>> candidates({String search = '', int offset = 0}) async {
    var query =
        _client.from('profiles').select().eq('role', UserRole.candidat.code);
    if (search.isNotEmpty) {
      // Ces signes ont un sens particulier dans une recherche.
      final text = search.replaceAllMapped(
          RegExp(r'[\\%_]'), (match) => '\\${match[0]}');
      query = query.ilike('name', '%$text%');
    }
    final rows = await _run(() => query
        .order('name', ascending: true)
        .order('id', ascending: true)
        .range(offset, offset + AccountService.accountPageSize - 1));
    return rows.map(Account.fromMap).toList();
  }

  @override
  Future<void> revokeTrainer(String userId) => _run(() =>
      _client.rpc<void>('revoke_trainer', params: {'target_user': userId}));

  @override
  Future<List<SharedContent>> contentsAfter(int version,
      {required int limit}) async {
    final rows = await _run(() => _client
        .from('shared_contents')
        .select('key, kind, payload, deleted, version')
        .gt('version', version)
        .order('version', ascending: true)
        .limit(limit));
    return rows.map(SharedContent.fromMap).toList();
  }

  @override
  Future<Map<String, Map<String, Object?>>> premiumContents(
      List<String> keys) async {
    if (_client.auth.currentUser == null) return const {};
    final rows = await _run(() => _client
        .from('premium_contents')
        .select('key, payload')
        .inFilter('key', keys));
    return {
      for (final row in rows)
        row['key'] as String: (row['payload'] as Map).cast<String, Object?>(),
    };
  }

  @override
  Future<void> publishContents(List<SharedContent> contents) =>
      _run(() => _client
          .from('shared_contents')
          .upsert([for (final content in contents) content.toMap()]));

  @override
  Future<TrainingRows> trainings() async => (
        sessions: await _allRows('training_sessions'),
        enrollments: await _allRows('training_enrollments'),
        payments: await _allRows('training_payments'),
      );

  @override
  Future<void> setTrainingDetails(
          String sessionId, Map<String, Object?> details) =>
      _run(() => _client.rpc<void>('set_training_session_details',
          params: {'target_session': sessionId, 'details': details}));

  @override
  Future<List<OpenTraining>> openTrainings() async {
    final rows =
        await _run(() => _client.rpc<List<dynamic>>('open_training_sessions'));
    return [
      for (final row in rows) OpenTraining.fromMap(row as Map<String, dynamic>)
    ];
  }

  @override
  Future<void> requestOpenTraining(String sessionId) =>
      _run(() => _client.rpc<String>('request_listed_training',
          params: {'target_session': sessionId}));

  @override
  Future<void> saveTrainingPayment(Map<String, Object?> payment) => _run(() =>
      _client.rpc<void>('save_training_payment', params: {'payment': payment}));

  @override
  Future<void> deleteTrainingPayment(String id) => _run(() => _client
      .rpc<void>('delete_training_payment', params: {'target_payment': id}));

  static const _files = 'formations';

  /// Un fichier peut être long à passer sur un réseau mobile.
  static const _fileTimeout = Duration(minutes: 3);

  @override
  Future<List<TrainingDocument>> trainingDocuments(String sessionId) async {
    final rows = await _run(() => _client
        .from('training_documents')
        .select()
        .eq('session_id', sessionId)
        .order('created_at', ascending: false)
        .limit(500));
    return rows.map(TrainingDocument.fromMap).toList();
  }

  /// Le fichier d'abord : la liste ne montre jamais un document absent.
  @override
  Future<void> addTrainingDocument(
      TrainingDocument document, Uint8List bytes) async {
    await _run(
        () => _client.storage.from(_files).uploadBinary(document.path, bytes,
            fileOptions: FileOptions(contentType: document.mimeType)),
        timeout: _fileTimeout);
    await _run(() => _client.from('training_documents').insert({
          'id': document.id,
          'session_id': document.sessionId,
          'title': document.title,
          'kind': document.kind.code,
          'extension': document.extension,
        }));
  }

  @override
  Future<Uint8List> readTrainingDocument(TrainingDocument document) =>
      _run(() => _client.storage.from(_files).download(document.path),
          timeout: _fileTimeout);

  @override
  Future<void> deleteTrainingDocument(TrainingDocument document) async {
    await _run(() => _client.storage.from(_files).remove([document.path]));
    await _run(() =>
        _client.from('training_documents').delete().eq('id', document.id));
  }

  /// Le serveur limite chaque réponse : la table est lue par morceaux.
  Future<List<Map<String, dynamic>>> _allRows(String table) async {
    const size = 500;
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final page = await _run(() => _client
          .from(table)
          .select()
          .order('id', ascending: true)
          .range(rows.length, rows.length + size - 1));
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  @override
  Future<String> createTrainingSession({
    required String name,
    required String concoursType,
    String? cycle,
    double feeAmount = 0,
  }) =>
      _run(() => _client.rpc<String>('create_training_session', params: {
            'session_name': name.trim(),
            'session_type': concoursType,
            'session_cycle': cycle,
            'session_fee': feeAmount,
          }));

  @override
  Future<void> setTrainingSessionStatus(String sessionId, String status) =>
      _run(() => _client.rpc<void>('set_training_session_status',
          params: {'target_session': sessionId, 'next_status': status}));

  @override
  Future<void> requestTraining(String code) =>
      _run(() => _client.rpc<String>('request_training_enrollment',
          params: {'session_code': code}));

  @override
  Future<void> cancelTraining(String enrollmentId) =>
      _run(() => _client.rpc<void>('cancel_training_enrollment',
          params: {'target_enrollment': enrollmentId}));

  @override
  Future<void> reviewTraining(String enrollmentId,
          {required bool approved, required bool opensAccess}) =>
      _run(() => _client.rpc<void>('review_training_enrollment', params: {
            'target_enrollment': enrollmentId,
            'approved': approved,
            'opens_access': opensAccess,
          }));

  @override
  Future<void> setTrainingAccess(String enrollmentId,
          {required bool opensAccess}) =>
      _run(() => _client.rpc<void>('set_training_access', params: {
            'target_enrollment': enrollmentId,
            'opens_access': opensAccess,
          }));

  @override
  Future<List<Map<String, dynamic>>> syncProgress(
      String deviceId, List<Map<String, Object?>> totals) async {
    final others = await _run(() => _client.rpc<List<dynamic>>(
        'sync_my_progress',
        params: {'device': deviceId, 'totals': totals}));
    return others.cast<Map<String, dynamic>>();
  }

  @override
  Future<({int version, Map<String, Object?> log})?> studyLog() async {
    final row = await _run(
        () => _client.from('study_logs').select('version, log').maybeSingle());
    if (row == null) return null;
    return (
      version: (row['version'] as num).toInt(),
      log: (row['log'] as Map).cast<String, Object?>()
    );
  }

  @override
  Future<int> saveStudyLog(int seen, Map<String, Object?> log) async {
    final version = await _run(() => _client
        .rpc<num>('save_my_study_log', params: {'seen': seen, 'new_log': log}));
    return version.toInt();
  }

  @override
  Future<List<Map<String, dynamic>>> premiumPlans() =>
      _run(() => _client.from('premium_plans').select().limit(200));

  @override
  Future<List<Map<String, dynamic>>> myPremium() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return const [];
    return _run(() => _client
        .from('premium_subscriptions')
        .select()
        .eq('user_id', id)
        .order('requested_at', ascending: false)
        .limit(50));
  }

  @override
  Future<List<Map<String, dynamic>>> pendingPremiumRequests() =>
      _run(() => _client
          .from('premium_subscriptions')
          .select()
          .eq('status', 'PENDING')
          .order('requested_at', ascending: true)
          .limit(200));

  @override
  Future<void> createPremiumPlan(Tariff tariff, PlanAudience audience) =>
      _run(() => _client
          .from('premium_plans')
          .insert({..._planRow(tariff), 'audience': audience.code}));

  static Map<String, Object?> _planRow(Tariff tariff) => {
        'name': tariff.name.trim(),
        'duration_days': tariff.days,
        'price': tariff.price,
        'benefits':
            tariff.details.trim().isEmpty ? null : tariff.details.trim(),
      };

  @override
  Future<void> updatePremiumPlan(String id, Tariff tariff) => _run(() =>
      _client.from('premium_plans').update(_planRow(tariff)).eq('id', id));

  @override
  Future<void> deletePremiumPlan(String id) => _run(() => _client
      .from('premium_plans')
      .update({'deleted': true, 'active': false}).eq('id', id));

  @override
  Future<void> setPremiumPlanActive(String id, {required bool active}) =>
      _run(() => _client
          .from('premium_plans')
          .update({'active': active}).eq('id', id));

  @override
  Future<void> requestPremium(String planId) => _run(() =>
      _client.rpc<String>('request_premium', params: {'target_plan': planId}));

  @override
  Future<void> cancelPremiumRequest(PlanAudience audience) =>
      _run(() => _client.rpc<void>('cancel_premium_request',
          params: {'target_audience': audience.code}));

  @override
  Future<void> reviewPremium(String id, {required bool approved}) =>
      _run(() => _client.rpc<void>('review_premium_request',
          params: {'target_request': id, 'approved': approved}));

  @override
  Future<bool> paymentsOpen() async {
    if (_client.auth.currentUser == null) return false;
    final row =
        await _run(() => _client.from('payment_settings').select().single());
    return row['enabled'] as bool;
  }

  @override
  Future<void> savePaymentsOpen(bool open) => _run(() => _client
      .from('payment_settings')
      .update({'enabled': open}).eq('only_row', true));

  @override
  Future<Map<String, dynamic>> premiumPaymentInfo() async => _client
              .auth.currentUser ==
          null
      ? const {}
      : await _run(() => _client.from('payment_settings').select().single());

  @override
  Future<void> savePremiumPaymentInfo(PremiumPaymentInfo info) =>
      _run(() => _client.rpc<void>('save_premium_payment_info', params: {
            'new_instructions': info.instructions.trim(),
            'new_methods': [for (final m in info.methods) m.toMap()],
          }));

  @override
  Future<void> setPremiumReference(String reference, PlanAudience audience) =>
      _run(() => _client.rpc<void>('set_premium_reference', params: {
            'reference': reference.trim(),
            'target_audience': audience.code,
          }));

  @override
  Future<TrainerAccess?> myTrainerAccess() async {
    if (_client.auth.currentUser == null) return null;
    final row = await _run(() => _client.rpc<dynamic>('my_trainer_access'));
    return row is Map
        ? TrainerAccess.fromMap(row.cast<String, dynamic>())
        : null;
  }

  @override
  Future<int> trainerTrialDays() async {
    final row =
        await _run(() => _client.from('payment_settings').select().single());
    return (row['trainer_trial_days'] as num).toInt();
  }

  @override
  Future<void> saveTrainerTrialDays(int days) => _run(() => _client
      .from('payment_settings')
      .update({'trainer_trial_days': days}).eq('only_row', true));

  @override
  Future<PaymentPage> startPayment(String planId) async {
    final data = await _payment({'action': 'start', 'plan': planId});
    final url = Uri.tryParse('${data['url']}');
    if (url == null || !url.isScheme('https') && !url.isScheme('http')) {
      throw const AccountException(_paymentDown);
    }
    return (
      id: data['id'] as String,
      url: url,
      amount: (data['amount'] as num).toInt(),
    );
  }

  @override
  Future<void> checkPayments() => _payment({'action': 'check'});

  Future<Map<dynamic, dynamic>> _payment(Map<String, Object> body) async {
    // Le serveur interroge plusieurs fois le prestataire.
    final response = await _run(
        () => _client.functions.invoke('paiement', body: body),
        timeout: const Duration(seconds: 60),
        functionDown: _paymentDown);
    final data = response.data;
    if (data is Map) return data;
    throw const AccountException(_paymentDown);
  }

  @override
  Future<List<Map<String, dynamic>>> premiumPayments(
      {required bool mine}) async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return const [];
    var query = _client.from('premium_payments').select();
    if (mine) query = query.eq('user_id', id);
    return _run(() => query.order('created_at', ascending: false).limit(50));
  }

  static List<ForumPost> _posts(List<dynamic> rows) =>
      [for (final row in rows) ForumPost.fromMap(row as Map<String, dynamic>)];

  @override
  Future<List<ForumPost>> forumTopics({DateTime? before}) async {
    var query = _client.from('forum_posts').select().not('title', 'is', null);
    if (before != null) {
      query = query.lt('created_at', before.toUtc().toIso8601String());
    }
    return _posts(await _run(() => query
        .order('created_at', ascending: false)
        .limit(AccountService.forumPageSize)));
  }

  @override
  Future<List<ForumPost>> forumReplies(String topicId) async =>
      _posts(await _run(() => _client
          .from('forum_posts')
          .select()
          .eq('parent_id', topicId)
          .order('created_at', ascending: true)
          .limit(500)));

  @override
  Future<List<ForumPost>> sessionMessages(String sessionId) async =>
      _posts(await _run(() => _client
          .from('forum_posts')
          .select()
          .eq('session_id', sessionId)
          .order('created_at', ascending: false)
          .limit(100)));

  @override
  Future<void> createForumPost(
          {required String body,
          String? title,
          String? sessionId,
          String? parentId}) =>
      _run(() => _client.rpc<String>('create_forum_post', params: {
            'post_body': body,
            'post_title': title,
            'target_session': sessionId,
            'target_parent': parentId,
          }));

  @override
  Future<void> deleteForumPost(String id) => _run(() =>
      _client.rpc<void>('delete_forum_post', params: {'target_post': id}));

  @override
  Future<void> reportForumPost(String id) => _run(() =>
      _client.rpc<void>('report_forum_post', params: {'target_post': id}));

  @override
  Future<AdminDashboard> adminDashboard() async => AdminDashboard.fromMap(
          await _run(() => _client.rpc<Map<String, dynamic>>('admin_dashboard'),
              messages: const {
            // Le serveur n'a pas encore cette fonction.
            'PGRST202': 'Les courbes et l\'activité apparaîtront ici dès que '
                'le serveur sera mis à jour.',
          }));

  @override
  Future<List<ForumPost>> reportedForumPosts() async => _posts(await _run(() =>
      _client.rpc<List<dynamic>>('reported_forum_posts', params: const {})));

  @override
  Future<void> keepForumPost(String id) => _run(
      () => _client.rpc<void>('keep_forum_post', params: {'target_post': id}));

  @override
  Future<List<Ad>> publishedAds({required int limit}) async {
    final rows = await _run(() => _client
        .from('announcements')
        .select()
        .eq('active', true)
        .eq('status', 'PUBLISHED')
        .order('created_at', ascending: false)
        .limit(limit));
    return [for (final row in rows) Ad.fromServer(row)];
  }

  @override
  Future<List<Ad>> managedAds({required bool mine}) async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return const [];
    var query = _client.from('announcements').select();
    if (mine) query = query.eq('author_id', id);
    final rows = await _run(
        () => query.order('created_at', ascending: false).limit(200));
    return [for (final row in rows) Ad.fromServer(row)];
  }

  @override
  Future<void> saveAd(Ad ad) {
    final values = {
      'title': ad.title,
      'body': ad.body ?? '',
      'link': ad.link ?? '',
      'active': ad.active,
    };
    final table = _client.from('announcements');
    return _run(() => ad.id.isEmpty
        ? table.insert(values)
        : table.update(values).eq('id', ad.id));
  }

  @override
  Future<void> deleteAd(String id) =>
      _run(() => _client.from('announcements').delete().eq('id', id));

  @override
  Future<void> reviewAd(String id, {required bool approved}) =>
      _run(() => _client.rpc<void>('review_announcement',
          params: {'target_announcement': id, 'approved': approved}));

  @override
  Future<String> askAssistant({
    required String system,
    required Object user,
    required int maxTokens,
  }) async {
    final response = await _run(
        () => _client.functions.invoke('assistant',
            body: {'system': system, 'user': user, 'max_tokens': maxTokens}),
        // Un peu plus long que le délai du serveur.
        timeout: const Duration(seconds: 130));
    final data = response.data;
    if (data is Map && data['answer'] is String) {
      return data['answer'] as String;
    }
    throw const AccountException(_assistantDown);
  }

  @override
  Future<AiAllowance> aiAllowance() async {
    final row = await _run(() =>
        _client.rpc<Map<String, dynamic>>('my_ai_allowance', params: const {}));
    return (
      enabled: row['enabled'] as bool,
      used: row['used'] as int,
      limit: row['limit'] as int,
    );
  }

  @override
  Future<AiLimits> aiLimits() async {
    final row = await _run(() => _client.from('ai_settings').select().single());
    return (
      enabled: row['enabled'] as bool,
      candidate: row['candidate_limit'] as int,
      staff: row['staff_limit'] as int,
      total: row['daily_total'] as int,
    );
  }

  @override
  Future<void> saveAiLimits(AiLimits limits) =>
      _run(() => _client.from('ai_settings').update({
            'enabled': limits.enabled,
            'candidate_limit': limits.candidate,
            'staff_limit': limits.staff,
            'daily_total': limits.total,
          }).eq('only_row', true));

  static const _assistantDown =
      'L\'assistant en ligne n\'a pas pu répondre. Réessayez plus tard.';

  static const _paymentDown =
      'Le service de paiement ne répond pas. Réessayez plus tard.';

  /// Traduit les erreurs du serveur en messages clairs.
  Future<T> _run<T>(Future<T> Function() action,
      {Duration timeout = _timeout,
      Map<String, String> messages = const {},
      String functionDown = _assistantDown}) async {
    try {
      // `async` transforme aussi les requêtes de lecture en vrai Future.
      return await Future<T>(() async => await action()).timeout(timeout);
    } on AuthRetryableFetchException {
      throw _offline;
    } on AuthException catch (error) {
      throw AccountException(_authMessage(error));
    } on PostgrestException catch (error) {
      final known = messages[error.code];
      if (known != null) throw AccountException(known);
      throw AccountException(switch (error.code) {
        '23505' => 'Votre demande est déjà en attente.',
        '42501' => 'Vous n\'avez pas l\'autorisation de faire cette action.',
        // Messages en français écrits dans nos propres fonctions.
        'P0001' || 'P0002' => error.message,
        _ => 'Le serveur a refusé la demande. Réessayez plus tard.',
      });
    } on StorageException catch (error) {
      throw AccountException(error.statusCode == '413'
          ? 'Ce fichier est trop lourd.'
          : 'Ce document n\'est pas disponible. Réessayez plus tard.');
    } on FunctionException catch (error) {
      // Statut 0 : la demande n'est pas partie.
      if (error.status == 0) throw _offline;
      final details = error.details;
      throw AccountException(details is Map && details['erreur'] is String
          ? details['erreur'] as String
          : functionDown);
    } on http.ClientException {
      throw _offline;
    } on TimeoutException {
      throw _offline;
    }
  }

  static const _offline = AccountException(
      'Serveur injoignable. Vérifiez votre connexion Internet.',
      offline: true);

  static const _wrongLogin = 'Adresse e-mail ou mot de passe incorrect.';

  static String _authMessage(AuthException error) => switch (error.code) {
        'invalid_credentials' => _wrongLogin,
        'user_already_exists' ||
        'email_exists' =>
          'Un compte existe déjà avec cette adresse. Connectez-vous.',
        'weak_password' => 'Mot de passe trop simple. Choisissez-en un autre.',
        'same_password' => 'Choisissez un mot de passe différent de l\'ancien.',
        'email_not_confirmed' => 'Cette adresse n\'est pas encore confirmée.',
        'email_address_invalid' ||
        'validation_failed' =>
          'Adresse e-mail incorrecte.',
        'otp_expired' => 'Code incorrect ou expiré.',
        'over_request_rate_limit' ||
        'over_email_send_rate_limit' =>
          'Trop d\'essais. Patientez quelques minutes.',
        'user_banned' => 'Ce compte est suspendu.',
        _ => 'Connexion impossible. Réessayez plus tard.',
      };
}
