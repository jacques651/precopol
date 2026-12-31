import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/account_service.dart';
import '../data/repositories/premium_repository.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/account_needed.dart';
import '../widgets/page_body.dart';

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
    if (mounted) await _read();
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
    var message = 'Demande Premium envoyée à l\'administrateur.';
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
      if (until != null)
        'Premium actif jusqu\'au ${two(until.day)}/${two(until.month)}/${until.year}.',
      if (_status.pending)
        'Votre demande est en attente de validation.'
      else if (until == null)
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
                                  onPressed:
                                      _busy || _status.pending || needsAccount
                                          ? null
                                          : () => _request(plan),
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
