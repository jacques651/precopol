import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/account_service.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Ouverture de l'assistant en ligne et limites par jour.
///
/// La clé du fournisseur ne se saisit pas ici : elle reste sur le serveur.
class AiLimitsScreen extends StatefulWidget {
  const AiLimitsScreen({super.key});

  @override
  State<AiLimitsScreen> createState() => _AiLimitsScreenState();
}

class _AiLimitsScreenState extends State<AiLimitsScreen> {
  final _candidate = TextEditingController();
  final _staff = TextEditingController();
  final _total = TextEditingController();
  bool _enabled = false;
  bool _loaded = false;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _candidate.dispose();
    _staff.dispose();
    _total.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final limits = await AccountService.instance!.aiLimits();
      if (!mounted) return;
      _enabled = limits.enabled;
      _candidate.text = '${limits.candidate}';
      _staff.text = '${limits.staff}';
      _total.text = '${limits.total}';
      _loaded = true;
      _error = null;
    } on AccountException catch (error) {
      _error = error.message;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    final candidate = int.tryParse(_candidate.text);
    final staff = int.tryParse(_staff.text);
    final total = int.tryParse(_total.text);
    if (candidate == null ||
        staff == null ||
        total == null ||
        candidate > 1000 ||
        staff > 1000 ||
        total > 100000) {
      setState(() => _error = 'Indiquez trois nombres : 1 000 au plus par '
          'personne, 100 000 au plus pour toute la plateforme.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AccountService.instance!.saveAiLimits((
        enabled: _enabled,
        candidate: candidate,
        staff: staff,
        total: total,
      ));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Réglages enregistrés.')));
      Navigator.pop(context);
    } on AccountException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  Widget _number(TextEditingController controller, String label) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TextField(
          controller: controller,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
              labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Réglages IA')),
        body: PageBody.narrow(
          child: _busy && !_loaded
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'La clé du fournisseur reste sur le serveur. Chaque '
                      'demande peut coûter de l\'argent : ces limites '
                      'protègent votre budget.',
                      style: TextStyle(fontSize: 13, color: AppTheme.muted),
                    ),
                    if (_loaded) ...[
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Assistant en ligne ouvert'),
                        subtitle: const Text(
                            'Fermé, il répond avec la banque de l\'appareil'),
                        value: _enabled,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _enabled = value),
                      ),
                      _number(_candidate, 'Demandes par jour et par candidat'),
                      _number(_staff, 'Demandes par jour et par formateur'),
                      _number(
                          _total, 'Demandes par jour pour toute la plateforme'),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(_error!,
                            style: TextStyle(color: AppTheme.danger)),
                      ),
                    const SizedBox(height: 20),
                    if (_loaded)
                      FilledButton.icon(
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Enregistrer'),
                        onPressed: _busy ? null : _save,
                      )
                    else
                      OutlinedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer'),
                        onPressed: () {
                          setState(() => _busy = true);
                          _load();
                        },
                      ),
                  ],
                ),
        ),
      );
}
