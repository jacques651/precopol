import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/features.dart';
import '../config/public_test.dart';
import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../state/app_state.dart';
import '../models/trainer_terms.dart';
import '../theme/app_theme.dart';
import '../widgets/account_needed.dart';
import '../widgets/page_body.dart';
import '../widgets/premium_payment_info.dart';
import 'payment_screen.dart';

/// Offres Premium et situation du candidat.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  final _repo = PremiumRepository();
  List<PremiumPlan> _plans = const [];
  PremiumStatus _status = const PremiumStatus();
  bool _loading = true;
  bool _busy = false;

  /// Paiement en ligne possible. Faux hors ligne ou sans compte.
  bool _payments = false;
  PremiumPaymentInfo _info = const PremiumPaymentInfo();
  String? _loadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Le compte peut être ouvert depuis cet écran.
    final id = context.watch<AppState>().user?.id;
    if (!_loading && id == _loadedFor) return;
    _loadedFor = id;
    _load();
  }

  /// Affiche d'abord la copie locale, puis les nouveautés du serveur.
  Future<void> _load() async {
    await _read();
    try {
      await _repo.refresh();
    } on AccountException {
      return; // Hors ligne : la dernière copie reste affichée.
    }
    if (!mounted) return;
    await _read();
    if (!mounted || context.read<AppState>().account == null) {
      _payments = false;
      return;
    }
    try {
      final info = await _repo.paymentInfo();
      if (mounted) setState(() => _info = info);
      if (!kOnlinePayment) return;
      final open = await _repo.paymentsOpen();
      if (mounted) setState(() => _payments = open);
      if (await _repo.settlePayments()) {
        await _repo.refresh();
        if (mounted) await _read();
      }
    } on AccountException {
      // La demande à l'administrateur reste possible sans ce service.
    }
  }

  /// Laisse choisir entre le paiement en ligne et l'administrateur.
  Future<void> _choose(PremiumPlan plan) async {
    if (!_payments || plan.price < 1) return _request(plan);
    final online = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${plan.name} · ${plan.price.toStringAsFixed(0)} F'),
        content: const Text('Payez par Orange Money ou Moov Money, ou réglez '
            'directement avec l\'administrateur, qui activera votre Premium.'),
        actions: [
          TextButton(
              onPressed:
                  _status.pending ? null : () => Navigator.pop(context, false),
              child: const Text('Voir l\'administrateur')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Payer en ligne')),
        ],
      ),
    );
    if (online == null || !mounted) return;
    if (!online) return _request(plan);
    await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => PaymentScreen(plan: plan)));
    if (mounted) await _load();
  }

  Future<void> _read() async {
    final user = context.read<AppState>().user;
    final plans = await _repo.plans();
    final status =
        user == null ? const PremiumStatus() : await _repo.statusFor(user.id);
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _status = status;
      _loading = false;
    });
  }

  Future<void> _request(PremiumPlan plan) async {
    final user = context.read<AppState>().user;
    if (user == null || _busy) return;
    setState(() => _busy = true);
    var message = _info.methods.isEmpty
        ? 'Demande Premium envoyée à l\'administrateur.'
        : 'Demande envoyée. Payez, puis notez la référence reçue.';
    try {
      await _repo.request(userId: user.id, planId: plan.id);
    } catch (error) {
      message = '$error';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    await _read();
    if (mounted) setState(() => _busy = false);
  }

  String get _message {
    final until = _status.activeUntil;
    String two(int value) => value.toString().padLeft(2, '0');
    return [
      if (kPublicTest)
        'Version de test : tout le contenu Premium est déjà ouvert, sans argent '
            'réel. Une demande envoyée ici se valide dans l\'espace '
            'administrateur. Le paiement par téléphone attend l\'ouverture d\'un '
            'compte chez PayDunya.',
      if (until != null)
        'Premium actif jusqu\'au ${two(until.day)}/${two(until.month)}/${until.year}.',
      if (_status.pending)
        _payments
            ? 'Votre demande est en attente. Vous pouvez aussi payer en ligne.'
            : 'Votre demande est en attente de validation par '
                'l\'administrateur.'
      else if (until == null && !kPublicTest)
        'Premium améliore l\'autoformation. Il ne donne pas accès aux '
            'formations encadrées.',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final needsAccount = state.hasServer && state.account == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      body: PageBody.narrow(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(_message,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)))),
                    const SizedBox(height: 16),
                    if (needsAccount) ...[
                      const AccountNeeded(
                          message: 'Pour demander le Premium, il faut un '
                              'compte. Vous le retrouverez sur tous vos '
                              'appareils.'),
                      const SizedBox(height: 16),
                    ],
                    if (!needsAccount && !_info.isEmpty) ...[
                      PremiumPaymentCard(
                          info: _info,
                          onReference:
                              _status.pending ? _repo.setReference : null),
                      const SizedBox(height: 16),
                    ],
                    for (final plan in _plans)
                      Card(
                          child: ListTile(
                              title: Text(plan.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              subtitle: Text([
                                '${plan.durationDays} jours',
                                if (plan.benefits != null) plan.benefits!,
                              ].join(' · ')),
                              trailing: FilledButton(
                                  style: FilledButton.styleFrom(
                                      minimumSize: const Size(96, 44)),
                                  onPressed: _busy ||
                                          needsAccount ||
                                          _status.pending &&
                                              (!_payments || plan.price < 1)
                                      ? null
                                      : () => _choose(plan),
                                  child: Text(
                                      '${plan.price.toStringAsFixed(0)} F')))),
                    if (_plans.isEmpty)
                      Text('Aucune offre Premium pour le moment.',
                          style: TextStyle(color: AppTheme.muted)),
                  ],
                ),
              ),
      ),
    );
  }
}
