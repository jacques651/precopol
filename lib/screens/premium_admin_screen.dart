import 'package:flutter/material.dart';

import '../data/repositories/premium_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

class PremiumAdminScreen extends StatefulWidget {
  const PremiumAdminScreen({super.key});
  @override
  State<PremiumAdminScreen> createState() => _PremiumAdminScreenState();
}

class _PremiumAdminScreenState extends State<PremiumAdminScreen> {
  final _repo = PremiumRepository();
  List<PremiumPlan> _plans = [];
  List<Map<String, Object?>> _pending = [];
  bool _loading = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final values = await Future.wait<Object>(
        [_repo.plans(activeOnly: false), _repo.pendingRequests()]);
    if (!mounted) return;
    setState(() {
      _plans = values[0] as List<PremiumPlan>;
      _pending = values[1] as List<Map<String, Object?>>;
      _loading = false;
    });
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final days = TextEditingController(text: '30');
    final price = TextEditingController(text: '0');
    final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
                title: const Text('Offre Premium'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Nom')),
                  TextField(
                      controller: days,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Durée en jours')),
                  TextField(
                      controller: price,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Prix FCFA'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Créer'))
                ]));
    if (ok == true && name.text.trim().isNotEmpty) {
      await _repo.createPlan(
          name: name.text,
          durationDays: int.tryParse(days.text) ?? 30,
          price: double.tryParse(price.text) ?? 0);
      await _load();
    }
  }

  Future<void> _review(Map<String, Object?> request, bool approved) async {
    final plan = _plans.where((p) => p.id == request['plan_id']).first;
    await _repo.review(
        id: request['id'] as String,
        approved: approved,
        durationDays: plan.durationDays);
    await _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _create,
          icon: const Icon(Icons.add),
          label: const Text('Nouvelle offre')),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                      Text('Demandes en attente',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary)),
                      for (final r in _pending)
                        Card(
                            child: ListTile(
                                title: Text(
                                    '${r['user_name']} · ${r['plan_name']}'),
                                trailing: Wrap(children: [
                                  IconButton(
                                      onPressed: () => _review(r, false),
                                      icon: Icon(Icons.close,
                                          color: AppTheme.danger)),
                                  IconButton(
                                      onPressed: () => _review(r, true),
                                      icon: Icon(Icons.check,
                                          color: AppTheme.success))
                                ]))),
                      const SizedBox(height: 16),
                      Text('Offres',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary)),
                      for (final p in _plans)
                        Card(
                            child: ListTile(
                                title: Text(p.name),
                                subtitle: Text(
                                    '${p.durationDays} jours · ${p.price.toStringAsFixed(0)} F')))
                    ])));
}
