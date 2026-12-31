import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../screens/premium_screen.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import 'study_widgets.dart';

/// Montre un contenu réservé aux abonnés Premium, ou comment l'obtenir.
///
/// Ce que l'appareil sait déjà suffit hors ligne. La version de test ouvre tout.
class PremiumGate extends StatefulWidget {
  const PremiumGate({
    super.key,
    required this.reserved,
    required this.received,
    required this.what,
    required this.onReceived,
    required this.child,
    this.closed,
  });

  final bool reserved;

  /// Faux tant que le serveur n'a pas envoyé la partie réservée.
  final bool received;

  /// Sujet de la phrase : « Ce corrigé ».
  final String what;

  /// Relit le contenu, que le serveur vient peut-être d'envoyer.
  final Future<void> Function() onReceived;
  final WidgetBuilder child;

  /// Habille la carte quand elle occupe toute la page.
  final Widget Function(Widget card)? closed;

  @override
  State<PremiumGate> createState() => _PremiumGateState();
}

class _PremiumGateState extends State<PremiumGate> {
  final _repo = PremiumRepository();
  bool? _active;

  @override
  void initState() {
    super.initState();
    if (widget.reserved && !kPublicTest) _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    try {
      await _read(state);
      if ((_active ?? false) && widget.received) return;
      await _repo.refresh();
      if (mounted) await _read(state);
      if ((_active ?? false) && !widget.received) {
        await state.syncContents();
        if (mounted) await widget.onReceived();
      }
    } on AccountException {
      // Hors ligne : la dernière situation connue reste affichée.
    } catch (error, stackTrace) {
      logRecoverableError('premium_gate', error, stackTrace);
    }
  }

  Future<void> _read(AppState state) async {
    final user = state.user;
    final active = !state.isCandidat ||
        (user != null && (await _repo.statusFor(user.id)).isActive);
    if (mounted) setState(() => _active = active);
  }

  Future<void> _open() async {
    await Navigator.push(context,
        MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    if (kPublicTest ||
        !widget.reserved ||
        ((active ?? false) && widget.received)) {
      return widget.child(context);
    }
    final card = active == null
        ? const Center(child: CircularProgressIndicator())
        : StudyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Icon(Icons.lock_outline, color: AppTheme.accent),
                  const SizedBox(width: 10),
                  const Expanded(child: CardTitle('Réservé au Premium')),
                ]),
                const SizedBox(height: 10),
                Text(
                    active
                        ? 'Votre Premium est actif. ${widget.what} arrivera '
                            'à la prochaine connexion à Internet.'
                        : '${widget.what} est réservé aux abonnés Premium.',
                    style: TextStyle(color: AppTheme.muted, height: 1.45)),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: active ? _load : _open,
                  child: Text(active ? 'Réessayer' : 'Voir les offres'),
                ),
              ],
            ),
          );
    return widget.closed?.call(card) ?? card;
  }
}

/// Petite étiquette dans une liste.
class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: AppTheme.tint, borderRadius: BorderRadius.circular(20)),
        child: Text('Premium',
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.accent)),
      );
}
