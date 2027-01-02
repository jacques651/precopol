import '../models/admin_dashboard.dart';
import '../models/trainer_terms.dart';
import '../utils/app_logger.dart';
import 'account_service.dart';
import 'premium_access.dart';
import 'repositories/premium_repository.dart';

/// Ce qui attend l'administrateur.
enum AdminTask {
  trainerRequests,
  subscriptions,
  questions,
  proposals,
  ads,
  reports
}

/// Ce qu'il faut régler avant d'accueillir les premiers candidats.
enum SetupStep { plans, payment, premium, share }

/// Tout ce que montre le tableau de bord de l'administrateur.
class AdminOverview {
  const AdminOverview({
    this.tasks = const {},
    this.figures,
    this.setup = const {},
    this.error,
  });

  /// Nombre d'éléments par tâche. Une tâche absente n'a pas pu être lue.
  final Map<AdminTask, int> tasks;

  /// Null tant que le serveur ne les donne pas.
  final AdminDashboard? figures;

  /// Réglages faits ou à faire. Un réglage absent n'a pas pu être lu.
  final Map<SetupStep, bool> setup;

  /// Pourquoi les chiffres manquent.
  final String? error;

  int get waiting => tasks.values.fold(0, (total, n) => total + n);

  int get setupDone => setup.values.where((done) => done).length;

  bool get setupKnown => setup.length == SetupStep.values.length;

  /// Lit chaque information à part : une panne n'efface pas les autres.
  static Future<AdminOverview> load(AccountService service) async {
    String? error;
    Future<T?> read<T>(Future<T> Function() action) async {
      try {
        return await action();
      } on AccountException catch (e) {
        error ??= e.message;
      } catch (e, stackTrace) {
        logRecoverableError('admin_overview', e, stackTrace);
      }
      return null;
    }

    final library = service.library.load();
    final counts = Future.wait<int?>([
      read(() async => (await service.pendingTrainerRequests()).length),
      read(() async => (await service.pendingPremiumRequests()).length),
      read(() async => (await service.adminQuestions())
          .where((question) => !question.isAnswered)
          .length),
      read(() async => (await library).common.proposals.length),
      read(() async => (await service.managedAds(mine: false))
          .where((ad) => ad.status == 'PENDING')
          .length),
      read(() async => (await service.reportedForumPosts()).length),
    ]);

    String? figuresError;
    Future<AdminDashboard?> readFigures() async {
      try {
        return await service.adminDashboard();
      } on AccountException catch (e) {
        figuresError = e.message;
      } catch (e, stackTrace) {
        logRecoverableError('admin_dashboard', e, stackTrace);
      }
      return null;
    }

    final plans = read(() async {
      final repository = PremiumRepository();
      await repository.refresh();
      return (await repository.plans()).isNotEmpty;
    });
    final payment = read(() async =>
        !PremiumPaymentInfo.fromMap(await service.premiumPaymentInfo())
            .isEmpty);
    final premium = read(() async =>
        (await PremiumContents().counts())
            .values
            .any((count) => count.premium > 0) ||
        (await library).common.files.any((file) => file.isPremium));

    final (numbers, figures, hasPlans, hasPayment, hasPremium) =
        await (counts, readFigures(), plans, payment, premium).wait;
    return AdminOverview(
      tasks: {
        for (final task in AdminTask.values)
          if (numbers[task.index] case final int count) task: count,
      },
      figures: figures,
      setup: {
        if (hasPlans != null) SetupStep.plans: hasPlans,
        if (hasPayment != null) SetupStep.payment: hasPayment,
        if (hasPremium != null) SetupStep.premium: hasPremium,
        if (figures != null) SetupStep.share: figures.candidates > 0,
      },
      error: figuresError ?? error,
    );
  }
}
