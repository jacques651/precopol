import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../models/tariff.dart';
import '../navigation/shell_nav.dart';
import '../screens/premium_screen.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'exam_date.dart';

/// Prévient le formateur que son essai ou son abonnement finit, puis qu'il est
/// fini. Rien ne s'affiche tant qu'aucune formule n'est à payer.
class TrainerAccessBanner extends StatefulWidget {
  const TrainerAccessBanner({super.key});

  /// Nombre de jours avant la fin où le rappel apparaît.
  static const notice = Duration(days: 5);

  @override
  State<TrainerAccessBanner> createState() => _TrainerAccessBannerState();
}

class _TrainerAccessBannerState extends State<TrainerAccessBanner> {
  TrainerAccess? _access;
  DateTime? _read;

  @override
  void initState() {
    super.initState();
    ShellNav.instance.addListener(_refresh);
    _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_refresh);
    super.dispose();
  }

  /// Relit en changeant de page, au plus une fois par minute.
  void _refresh() {
    final read = _read;
    if (read != null &&
        DateTime.now().difference(read) < const Duration(minutes: 1)) {
      return;
    }
    _load();
  }

  Future<void> _load() async {
    _read = DateTime.now();
    try {
      final access = await AccountService.instance?.myTrainerAccess();
      if (mounted) setState(() => _access = access);
    } on AccountException {
      // Hors ligne : la dernière situation connue reste affichée.
    } catch (error, stackTrace) {
      logRecoverableError('trainer_access', error, stackTrace);
    }
  }

  Future<void> _open() async {
    await ShellNav.instance.navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
            builder: (_) =>
                const PremiumScreen(audience: PlanAudience.trainer)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final end = access?.end;
    if (access == null || !access.billed) return const SizedBox.shrink();
    if (!access.locked &&
        (end == null ||
            end.difference(DateTime.now()) > TrainerAccessBanner.notice)) {
      return const SizedBox.shrink();
    }
    final what = access.onTrial ? 'Votre essai gratuit' : 'Votre abonnement';
    return Material(
      color: AppTheme.warningFill,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                access.locked
                    ? '$what est terminé. Vous pouvez tout relire ; choisissez '
                        'une formule pour créer et publier de nouveau.'
                    : '$what se termine le ${longDate(end!)}.',
                style: const TextStyle(
                    color: AppTheme.onFill, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 10),
            TextButton(
                style: TextButton.styleFrom(foregroundColor: AppTheme.onFill),
                onPressed: _open,
                child: const Text('Voir les formules',
                    style: TextStyle(decoration: TextDecoration.underline))),
          ],
        ),
      ),
    );
  }
}
