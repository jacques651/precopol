import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../config/server_config.dart';
import '../data/account_service.dart';
import '../models/account.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/app_logger.dart';
import '../widgets/contact_links.dart';
import '../widgets/page_body.dart';
import 'legal_screen.dart';

enum _Step { signIn, signUp, confirm, forgot, reset }

/// Connexion et création de compte.
class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    this.create = false,
    this.space = UserRole.candidat,
    this.emailEnabled = ServerConfig.emailEnabled,
  });

  /// Ouvre directement la création de compte.
  final bool create;

  /// Espace que la personne veut ouvrir. Un compte administrateur ne se crée
  /// pas ici, et le concours n'est demandé qu'à un candidat.
  final UserRole space;

  final bool emailEnabled;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  static const _minPassword = 8;

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  late _Step _step = widget.create ? _Step.signUp : _Step.signIn;
  ConcoursType _type = ConcoursType.professionnel;
  Cycle _cycle = Cycle.officier;
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = context.read<AppState>().user;
    if (user != null) {
      _name.text = user.name;
      _type = user.concoursType;
      _cycle = user.cycle;
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _email, _password, _code]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _go(_Step step) => setState(() {
        _step = step;
        _error = null;
        _code.clear();
        if (step == _Step.reset) _password.clear();
      });

  /// Ce qui empêche l'envoi, ou null. Voir docs/CHAMPS_BLOQUANTS.md.
  String? _missing() {
    if (_step == _Step.signUp && _name.text.trim().isEmpty) {
      return 'Indiquez votre nom.';
    }
    if (!_email.text.contains('@')) return 'Indiquez votre adresse e-mail.';
    if ((_step == _Step.confirm || _step == _Step.reset) &&
        _code.text.trim().isEmpty) {
      return 'Saisissez le code reçu par e-mail.';
    }
    if (_step == _Step.signIn && _password.text.isEmpty) {
      return 'Saisissez votre mot de passe.';
    }
    if ((_step == _Step.signUp || _step == _Step.reset) &&
        _password.text.length < _minPassword) {
      return 'Choisissez un mot de passe d\'au moins $_minPassword caractères.';
    }
    return null;
  }

  Future<void> _submit() async {
    final service = AccountService.instance;
    if (service == null || _busy) return;
    final missing = _missing();
    if (missing != null) {
      setState(() => _error = missing);
      return;
    }
    final state = context.read<AppState>();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      Account? account;
      switch (_step) {
        case _Step.signIn:
          account = await service.signIn(
              email: _email.text, password: _password.text);
          if (widget.space == UserRole.admin &&
              account.role != UserRole.admin) {
            await service.signOut();
            throw const AccountException(
                'Ce compte n\'est pas celui d\'un administrateur.');
          }
        case _Step.signUp:
          account = await service.signUp(
            email: _email.text,
            password: _password.text,
            name: _name.text,
            cycle: _cycle,
            concoursType: _type,
          );
          if (account == null && mounted) _go(_Step.confirm);
        case _Step.confirm:
          account =
              await service.confirmEmail(email: _email.text, code: _code.text);
        case _Step.forgot:
          await service.sendResetCode(_email.text);
          if (mounted) _go(_Step.reset);
        case _Step.reset:
          account = await service.resetPassword(
            email: _email.text,
            code: _code.text,
            password: _password.text,
          );
      }
      if (account == null) return;
      final openSpace = _step == _Step.signIn && !kPublicTest;
      await state.useAccount(account, enter: true);
      if (openSpace) {
        if (account.role == UserRole.admin) await state.enterAdmin();
        if (account.role == UserRole.formateur) await state.enterFormateur();
      }
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on AccountException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error, stackTrace) {
      logRecoverableError('account_screen', error, stackTrace);
      if (mounted) {
        setState(() =>
            _error = 'Enregistrement impossible sur cet appareil. Rechargez '
                'l\'application, puis réessayez.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title => switch (_step) {
        _Step.signIn when widget.space == UserRole.admin =>
          'Espace administrateur',
        _Step.signIn => 'Se connecter',
        _Step.signUp => 'Créer un compte',
        _Step.confirm => 'Confirmer votre adresse',
        _Step.forgot || _Step.reset => 'Nouveau mot de passe',
      };

  String get _action => switch (_step) {
        _Step.signIn => 'Se connecter',
        _Step.signUp => 'Créer mon compte',
        _Step.confirm => 'Confirmer',
        _Step.forgot => 'Recevoir un code',
        _Step.reset => 'Enregistrer',
      };

  String get _intro => switch (_step) {
        _Step.signIn when widget.space == UserRole.admin =>
          'Cette page est réservée à l\'administrateur de PRECO-POL.',
        _Step.signUp when widget.space == UserRole.formateur =>
          'Créez d\'abord votre compte. Vous remplirez ensuite votre demande '
              'de formateur.',
        _Step.signIn => 'Utilisez l\'adresse et le mot de passe de votre '
            'compte PRECO-POL.',
        _Step.signUp => 'Votre parcours et vos résultats sur cet appareil '
            'seront rattachés à votre compte.',
        _Step.confirm ||
        _Step.reset =>
          'Un code a été envoyé à ${_email.text.trim()}.',
        _Step.forgot => 'Vous recevrez un code par e-mail pour choisir un '
            'nouveau mot de passe.',
      };

  @override
  Widget build(BuildContext context) {
    final asksEmail = _step != _Step.confirm && _step != _Step.reset;
    final asksPassword = _step != _Step.confirm && _step != _Step.forgot;
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text(_title)),
      body: PageBody.narrow(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(_intro,
                  style: TextStyle(color: AppTheme.muted, height: 1.5)),
              const SizedBox(height: 20),
              if (_step == _Step.signUp) ...[
                _field(_name, 'Nom et prénom',
                    capitalization: TextCapitalization.words,
                    autofill: AutofillHints.name),
                if (widget.space == UserRole.candidat) ..._contest(),
              ],
              if (asksEmail)
                _field(_email, 'Adresse e-mail',
                    keyboard: TextInputType.emailAddress,
                    autofill: AutofillHints.email),
              if (!asksEmail)
                _field(_code, 'Code reçu par e-mail',
                    keyboard: TextInputType.number,
                    autofill: AutofillHints.oneTimeCode),
              if (asksPassword) _passwordField(),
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
                child: Text(_busy ? 'Un instant...' : _action),
              ),
              const SizedBox(height: 8),
              if (_step == _Step.signUp)
                TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const LegalScreen())),
                  child: const Text(
                      'En créant un compte, vous acceptez les conditions '
                      'd\'utilisation. Les lire.',
                      textAlign: TextAlign.center),
                ),
              ..._links(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _links() => [
        if (_step == _Step.signIn) ...[
          if (widget.space != UserRole.admin)
            TextButton(
              onPressed: _busy ? null : () => _go(_Step.signUp),
              child: const Text('Pas encore de compte ? Créer un compte'),
            ),
          if (widget.emailEnabled)
            TextButton(
              onPressed: _busy ? null : () => _go(_Step.forgot),
              child: const Text('Mot de passe oublié'),
            )
          else if (widget.space != UserRole.admin) ...[
            Text(
              'Mot de passe oublié ? Contactez l\'administrateur.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.muted, fontSize: 13),
            ),
            const ContactLinks(),
          ],
        ] else
          TextButton(
            onPressed: _busy ? null : () => _go(_Step.signIn),
            child: const Text('J\'ai déjà un compte'),
          ),
      ];

  List<Widget> _contest() => [
        DropdownButtonFormField<ConcoursType>(
          initialValue: _type,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Type de concours'),
          items: [
            for (final item in ConcoursType.values)
              DropdownMenuItem(value: item, child: Text(item.label)),
          ],
          onChanged: (value) => setState(() {
            _type = value ?? _type;
            if (!_type.corps.contains(_cycle)) _cycle = _type.corps.first;
          }),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<Cycle>(
          // Le choix possible dépend du type : repart de la bonne valeur.
          key: ValueKey(_type),
          initialValue: _cycle,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Cycle préparé'),
          items: [
            for (final item in _type.corps)
              DropdownMenuItem(value: item, child: Text(item.label)),
          ],
          onChanged: (value) => setState(() => _cycle = value ?? _cycle),
        ),
        const SizedBox(height: 14),
      ];

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    String? autofill,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          keyboardType: keyboard,
          textCapitalization: capitalization,
          autocorrect: false,
          autofillHints: autofill == null ? null : [autofill],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _passwordField() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: _password,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: [
            _step == _Step.signIn
                ? AutofillHints.password
                : AutofillHints.newPassword,
          ],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Mot de passe',
            helperText: _step == _Step.signIn
                ? null
                : 'Au moins $_minPassword caractères',
            suffixIcon: IconButton(
              tooltip: _hidden
                  ? 'Afficher le mot de passe'
                  : 'Masquer le mot de passe',
              icon: Icon(_hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ),
        ),
      );
}
