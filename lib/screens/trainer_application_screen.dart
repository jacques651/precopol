import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/account_service.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Parcours candidat pour demander l'accès à l'espace formateur.
class TrainerApplicationScreen extends StatefulWidget {
  const TrainerApplicationScreen({super.key});

  @override
  State<TrainerApplicationScreen> createState() =>
      _TrainerApplicationScreenState();
}

class _TrainerApplicationScreenState extends State<TrainerApplicationScreen> {
  final _repository = TrainerApplicationRepository();
  final _nameController = TextEditingController();
  TrainerApplication? _application;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = context.read<AppState>().user;
    if (user == null) return;
    try {
      final application = await _repository.latest(user.id);
      if (!mounted) return;
      setState(() {
        _application = application;
        _error = null;
        _loading = false;
      });
    } on AccountException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    final user = state.user;
    final name = _nameController.text.trim();
    if (user == null || name.isEmpty) return;
    setState(() => _submitting = true);
    try {
      await _repository.request(user.id, name);
      if (!mounted) return;
      _nameController.clear();
      await _load();
    } on AccountException catch (error) {
      _show(error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _show(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openTrainerSpace() async {
    final application = _application;
    if (application?.code == null) return;
    final opened = await context.read<AppState>().enterFormateur(
          name: application!.name,
          code: application.code!,
        );
    if (!mounted) return;
    if (!opened) {
      _show('Accès indisponible. Vérifiez votre connexion Internet.');
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final userName = context.watch<AppState>().user?.name ?? '';
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Devenir formateur')),
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Icon(Icons.school_outlined,
                        size: 48, color: AppTheme.primary),
                    const SizedBox(height: 14),
                    const Text('Candidature formateur',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'Déposez votre demande. L’administrateur la valide avant l’ouverture de votre espace personnel.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.muted, height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    _content(userName),
                  ],
                )),
    );
  }

  Widget _content(String userName) {
    if (_error != null) {
      return Column(
        children: [
          Text(_error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.danger)),
          TextButton(onPressed: _load, child: const Text('Réessayer')),
        ],
      );
    }
    final application = _application;
    if (application == null) {
      return Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Votre identité candidat : $userName',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom à afficher comme formateur',
                  hintText: 'Ex. Centre de formation X',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: const Icon(Icons.send_outlined),
                label: Text(_submitting ? 'Envoi...' : 'Envoyer ma demande'),
              ),
            ],
          ),
        ),
      );
    }

    final approved = application.status == 'APPROVED';
    final refused = application.status == 'REFUSED';
    final color = approved
        ? AppTheme.success
        : refused
            ? AppTheme.danger
            : AppTheme.accent;
    final icon = approved
        ? Icons.verified_outlined
        : refused
            ? Icons.cancel_outlined
            : Icons.hourglass_top_outlined;
    final label = approved
        ? 'Demande acceptée'
        : refused
            ? 'Demande refusée'
            : 'Demande en attente';
    final detail = approved
        ? 'Votre espace formateur est prêt.'
        : refused
            ? 'Vous pouvez contacter l’administration pour plus d’informations.'
            : 'L’administration examinera votre demande prochainement.';
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, color: color, size: 42),
            const SizedBox(height: 12),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 8),
            Text(application.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.muted)),
            if (approved) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _openTrainerSpace,
                icon: const Icon(Icons.login),
                label: const Text('Ouvrir mon espace formateur'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
