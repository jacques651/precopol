import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../models/account.dart';
import '../navigation/shell_nav.dart';
import '../theme/app_theme.dart';

/// Formateurs autorisés, avec retrait de l'accès. Remplace les codes quand
/// les comptes sont sur le serveur.
class TrainerAccessList extends StatefulWidget {
  const TrainerAccessList({super.key});

  @override
  State<TrainerAccessList> createState() => _TrainerAccessListState();
}

class _TrainerAccessListState extends State<TrainerAccessList> {
  List<Account>? _trainers;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // La rubrique reste en mémoire : relit la liste à chaque navigation, par
    // exemple après la validation d'une demande.
    ShellNav.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ShellNav.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final trainers = await AccountService.instance!.trainers();
      if (!mounted) return;
      setState(() {
        _trainers = trainers;
        _error = null;
      });
    } on AccountException catch (error) {
      // Une liste déjà affichée vaut mieux qu'un message d'erreur.
      if (mounted && _trainers == null) {
        setState(() => _error = error.message);
      }
    }
  }

  Future<void> _revoke(Account trainer) async {
    final name = trainer.trainerName ?? trainer.name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirer l\'accès'),
        content: Text('$name ne pourra plus ouvrir l\'espace formateur. Son '
            'compte candidat reste actif.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await AccountService.instance!.revokeTrainer(trainer.id);
      await _load();
    } on AccountException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trainers = _trainers;
    if (_error != null) return _message(_error!);
    if (trainers == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (trainers.isEmpty) {
      return _message('Aucun formateur pour le moment. Validez une demande '
          'pour ouvrir un accès.');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final trainer in trainers)
            Card(
              child: ListTile(
                leading: Icon(Icons.school_outlined, color: AppTheme.accent),
                title: Text(trainer.trainerName ?? trainer.name,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(trainer.name),
                trailing: TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                  onPressed: _busy ? null : () => _revoke(trainer),
                  child: const Text('Retirer'),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.muted, height: 1.5)),
              const SizedBox(height: 12),
              TextButton(onPressed: _load, child: const Text('Actualiser')),
            ],
          ),
        ),
      );
}
