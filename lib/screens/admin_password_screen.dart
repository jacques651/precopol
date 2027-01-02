import 'package:flutter/material.dart';

import '../data/account_service.dart';
import '../data/admin_account.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/password_field.dart';

/// Changement du mot de passe de l'administrateur : celui de son compte en
/// ligne avec un serveur, celui de cet appareil sinon.
class AdminPasswordScreen extends StatefulWidget {
  const AdminPasswordScreen({super.key, this.local});

  final AdminAccount? local;

  @override
  State<AdminPasswordScreen> createState() => _AdminPasswordScreenState();
}

class _AdminPasswordScreenState extends State<AdminPasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  final _service = AccountService.instance;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  String? _missing() {
    if (_current.text.isEmpty) return 'Saisissez votre mot de passe actuel.';
    if (_next.text.length < AdminAccount.minPassword) {
      return 'Choisissez un mot de passe d\'au moins '
          '${AdminAccount.minPassword} caractères.';
    }
    if (_next.text == _current.text) {
      return 'Choisissez un mot de passe différent de l\'ancien.';
    }
    if (_next.text != _again.text) {
      return 'Les deux nouveaux mots de passe sont différents.';
    }
    return null;
  }

  Future<String?> _save() async {
    try {
      final service = _service;
      if (service != null) {
        await service.changePassword(current: _current.text, next: _next.text);
        return null;
      }
      final changed = await (widget.local ?? AdminAccount())
          .changePassword(_current.text, _next.text);
      return changed ? null : 'Le mot de passe actuel est incorrect.';
    } on AccountException catch (error) {
      return error.message;
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final missing = _missing();
    setState(() {
      _error = missing;
      _busy = missing == null;
    });
    if (missing != null) return;
    final error = await _save();
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Changer mon mot de passe')),
        body: PageBody.narrow(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                  _service != null
                      ? 'Le nouveau mot de passe vaudra sur tous vos appareils.'
                      : 'Le nouveau mot de passe vaudra sur cet appareil '
                          'seulement. Notez-le : il ne peut pas être retrouvé.',
                  style: TextStyle(color: AppTheme.muted, height: 1.5)),
              const SizedBox(height: 20),
              PasswordField(controller: _current, label: 'Mot de passe actuel'),
              const SizedBox(height: 14),
              PasswordField(
                  controller: _next,
                  label: 'Nouveau mot de passe',
                  helper: 'Au moins ${AdminAccount.minPassword} caractères',
                  isNew: true),
              const SizedBox(height: 14),
              PasswordField(
                  controller: _again,
                  label: 'Répétez le nouveau mot de passe',
                  isNew: true,
                  onSubmitted: _submit),
              const SizedBox(height: 14),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!,
                        style: TextStyle(
                            color: AppTheme.danger,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Un instant...' : 'Enregistrer'),
              ),
            ],
          ),
        ),
      );
}
