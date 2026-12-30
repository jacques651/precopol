import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/premium_repository.dart';
import '../state/app_state.dart';
import '../widgets/page_body.dart';

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  final _repo = PremiumRepository();
  List<PremiumPlan> _plans = const [];
  PremiumSubscription? _subscription;
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = context.read<AppState>().user;
    final plans = await _repo.plans();
    final sub = user == null ? null : await _repo.currentFor(user.id);
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _subscription = sub;
      _loading = false;
    });
  }

  Future<void> _request(PremiumPlan plan) async {
    final user = context.read<AppState>().user;
    if (user == null) return;
    await _repo.request(userId: user.id, planId: plan.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Demande Premium envoyée à l’administrateur.')));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Premium autonome')),
        body: PageBody.narrow(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                                _subscription?.isActive == true
                                    ? 'Premium actif jusqu’au ${_subscription!.expiresAt}'
                                    : _subscription?.status == 'PENDING'
                                        ? 'Votre demande Premium est en attente de validation.'
                                        : 'Premium améliore l’autoformation. Il ne donne pas accès aux formations encadrées.',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)))),
                    const SizedBox(height: 16),
                    for (final plan in _plans)
                      Card(
                          child: ListTile(
                              title: Text(plan.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              subtitle: Text(
                                  '${plan.durationDays} jours · ${plan.benefits ?? 'Accès autonome enrichi'}'),
                              trailing: FilledButton(
                                  style: FilledButton.styleFrom(
                                      minimumSize: const Size(96, 44)),
                                  onPressed: _subscription?.status == 'PENDING'
                                      ? null
                                      : () => _request(plan),
                                  child: Text(
                                      '${plan.price.toStringAsFixed(0)} F')))),
                    if (_plans.isEmpty)
                      const Text('Aucune offre Premium active pour le moment.'),
                  ])),
      );
}
