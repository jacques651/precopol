import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/password_field.dart';

/// Connexion de l'administrateur, quand il n'y a pas de serveur commun.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_name.text.trim().isEmpty || _password.text.isEmpty) {
      setState(
          () => _error = 'Saisissez votre identifiant et votre mot de passe.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final opened = await context
        .read<AppState>()
        .enterAdmin(identifier: _name.text, password: _password.text);
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    _password.clear();
    setState(() {
      _busy = false;
      _error = 'Identifiant ou mot de passe incorrect.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Espace administrateur')),
        body: PageBody.narrow(
          child: AutofillGroup(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                    'Cet espace est réservé à l\'administrateur de la '
                    'plateforme.',
                    style: TextStyle(color: AppTheme.muted, height: 1.5)),
                const SizedBox(height: 20),
                TextField(
                  controller: _name,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Identifiant'),
                ),
                const SizedBox(height: 14),
                PasswordField(
                    controller: _password,
                    label: 'Mot de passe',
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
                  child: Text(_busy ? 'Un instant...' : 'Se connecter'),
                ),
              ],
            ),
          ),
        ),
      );
}
