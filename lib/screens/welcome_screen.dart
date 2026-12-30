import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formateur_code_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Écran de lancement : choix du profil (Candidat, Formateur, Administrateur).
/// Le Candidat accède sans code ; le Formateur et l'Administrateur saisissent
/// un code d'accès.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _settings = SettingsRepository();
  final _codes = FormateurCodeRepository();

  /// Profil sélectionné. Null = on affiche les trois cartes de profil.
  UserRole? _selected;

  ConcoursType _type = ConcoursType.professionnel;
  Cycle _cycle = Cycle.officier;
  final _codeC = TextEditingController();
  final _nameC = TextEditingController();
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AppState>().user;
    if (u != null) {
      _type = u.concoursType;
      _cycle = u.cycle;
    }
  }

  @override
  void dispose() {
    _codeC.dispose();
    _nameC.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _startCandidat() async {
    await context.read<AppState>().setProfile(_cycle, _type);
    // Le rôle reste candidat : il faut donc fermer explicitement cet écran.
    if (mounted) _returnToRoot();
  }

  Future<void> _startFormateur() async {
    final appState = context.read<AppState>();
    setState(() => _checking = true);
    final valid = await _codes.isValid(_codeC.text);
    if (!mounted) return;
    setState(() => _checking = false);
    if (!valid) {
      _snack('Code d\'accès formateur incorrect ou désactivé.');
      return;
    }
    await _codes.markUsed(_codeC.text, _nameC.text.trim());
    // Libère le clavier avant de basculer l'écran racine.
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    await appState.enterFormateur(
      name: _nameC.text.trim(),
      code: _codeC.text.trim(),
    );
    _returnToRoot();
  }

  Future<void> _startAdmin() async {
    final appState = context.read<AppState>();
    setState(() => _checking = true);
    final ok = await _settings.checkAdminCode(_codeC.text);
    if (!mounted) return;
    setState(() => _checking = false);
    if (!ok) {
      _snack('Code administrateur incorrect.');
      return;
    }
    // Libère le clavier avant de basculer l'écran racine.
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    await appState.enterAdmin();
    _returnToRoot();
  }

  /// Ferme l'écran d'accès : le routeur racine affiche alors le bon espace.
  void _returnToRoot() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _select(UserRole role) {
    _codeC.clear();
    setState(() => _selected = role);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navy,
      body: SafeArea(
        child: _selected == null ? _profilePicker() : _profileForm(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Étape 1 : les trois profils
  // ---------------------------------------------------------------------------
  Widget _profilePicker() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.20),
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Image.asset(
                'assets/images/preco_pn_logo.jpeg',
                height: 92,
                width: 92,
                filterQuality: FilterQuality.high,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'PRECO-PN',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Choisis ton profil pour continuer',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 28),
          _profileCard(
            role: UserRole.candidat,
            icon: Icons.school,
            title: 'Candidat',
            subtitle: 'Préparer le concours — accès libre, sans code',
            badge: 'Sans code',
          ),
          const SizedBox(height: 14),
          _profileCard(
            role: UserRole.admin,
            icon: Icons.admin_panel_settings,
            title: 'Administrateur',
            subtitle:
                'Valider les demandes et piloter la plateforme — code requis',
            badge: 'Code requis',
          ),
        ],
      ),
    );
  }

  Widget _profileCard({
    required UserRole role,
    required IconData icon,
    required String title,
    required String subtitle,
    required String badge,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _select(role),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppTheme.navy.withValues(alpha: 0.10),
                child: Icon(icon, color: AppTheme.navy, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(title,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.navy)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: (role == UserRole.candidat
                                    ? AppTheme.success
                                    : AppTheme.accent)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(badge,
                              style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: role == UserRole.candidat
                                      ? AppTheme.success
                                      : AppTheme.accent)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 12.5, color: Colors.grey.shade700)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Étape 2 : formulaire selon le profil
  // ---------------------------------------------------------------------------
  Widget _profileForm() {
    final role = _selected!;
    final canSubmit =
        role == UserRole.candidat ? true : _codeC.text.trim().isNotEmpty;
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed:
                _checking ? null : () => setState(() => _selected = null),
            icon: const Icon(Icons.arrow_back, color: Colors.white70, size: 20),
            label:
                const Text('Retour', style: TextStyle(color: Colors.white70)),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                Text(role.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 18),
                if (role == UserRole.candidat) ..._candidateFields(),
                if (role == UserRole.formateur) ..._formateurFields(),
                if (role == UserRole.admin) ..._adminFields(),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.navy,
                minimumSize: const Size.fromHeight(54),
                disabledBackgroundColor: Colors.white38,
              ),
              onPressed: (_checking || !canSubmit)
                  ? null
                  : () {
                      switch (role) {
                        case UserRole.candidat:
                          _startCandidat();
                          break;
                        case UserRole.formateur:
                          _startFormateur();
                          break;
                        case UserRole.admin:
                          _startAdmin();
                          break;
                      }
                    },
              child: _checking
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(
                      role == UserRole.candidat
                          ? 'Commencer'
                          : 'Accéder à mon espace',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _candidateFields() => [
        const Text(
          'Aucun code n’est requis. Choisissez simplement le concours préparé.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 13),
        ),
        const SizedBox(height: 18),
        DropdownButtonFormField<ConcoursType>(
          initialValue: _type,
          dropdownColor: AppTheme.navy,
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          iconEnabledColor: Colors.white,
          decoration: _darkInput('Type de concours'),
          items: ConcoursType.values
              .map((item) =>
                  DropdownMenuItem(value: item, child: Text(item.label)))
              .toList(),
          onChanged: (value) => _setType(value ?? _type),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<Cycle>(
          initialValue: _cycle,
          dropdownColor: AppTheme.navy,
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          iconEnabledColor: Colors.white,
          decoration: _darkInput('Corps préparé'),
          items: _type.corps
              .map((item) =>
                  DropdownMenuItem(value: item, child: Text(_corpsLabel(item))))
              .toList(),
          onChanged: (value) => setState(() => _cycle = value ?? _cycle),
        ),
      ];

  List<Widget> _formateurFields() => [
        const Text(
          'L\'espace Formateur nécessite un abonnement dédié. Saisis le code '
          'd\'accès qui t\'a été remis par l\'administrateur.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 13),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _nameC,
          style: const TextStyle(color: Colors.white),
          decoration: _darkInput('Nom du formateur / centre'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _codeC,
          style: const TextStyle(color: Colors.white),
          textCapitalization: TextCapitalization.characters,
          decoration: _darkInput('Code d\'accès formateur'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        _hint('Codes de démonstration : '
            '${FormateurCodeRepository.defaultCodes.first['code']} '
            '(fournis par ton administrateur).'),
      ];

  List<Widget> _adminFields() => [
        const Text(
          'Espace réservé à l\'administration de la plateforme : création et '
          'gestion des codes d\'accès formateurs.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, height: 1.5, fontSize: 13),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _codeC,
          style: const TextStyle(color: Colors.white),
          textCapitalization: TextCapitalization.characters,
          decoration: _darkInput('Code administrateur'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        _hint('Code par défaut : ${SettingsRepository.kDefaultAdminCode} '
            '(pense à le modifier dans l\'espace admin).'),
      ];

  Widget _hint(String t) => Text(t,
      textAlign: TextAlign.center,
      style: const TextStyle(color: Colors.white54, fontSize: 12));

  InputDecoration _darkInput(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white38),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white),
        ),
      );

  void _setType(ConcoursType t) {
    setState(() {
      _type = t;
      if (!_type.corps.contains(_cycle)) _cycle = _type.corps.first;
    });
  }

  String _corpsLabel(Cycle c) {
    switch (c) {
      case Cycle.sousOfficier:
        return 'Sous-officier';
      case Cycle.officier:
        return 'Officier';
      case Cycle.commissaire:
        return 'Commissaire';
    }
  }
}
