import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/public_test.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/formation_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../models/participant.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/account_needed.dart';
import '../widgets/page_body.dart';

/// Demande d'accès à une session. Le compte candidat reste permanent et libre.
class JoinFormationScreen extends StatefulWidget {
  const JoinFormationScreen({super.key});

  @override
  State<JoinFormationScreen> createState() => _JoinFormationScreenState();
}

class _JoinFormationScreenState extends State<JoinFormationScreen> {
  final _settings = SettingsRepository();
  final _codeController = TextEditingController();
  bool _busy = false;
  bool _loading = true;
  String _status = 'aucun';
  String? _name;
  String? _code;

  /// Version de test : formations ouvertes sur cet appareil.
  List<Formation> _nearby = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final values = await Future.wait<String?>([
      _settings.participantFormationStatus(),
      _settings.participantFormateurName(),
      _settings.participantFormationCode(),
    ]);
    if (!mounted) return;
    final state = context.read<AppState>();
    final nearby = kPublicTest
        ? await FormationRepository().discoverableFor(
            concoursType: state.concoursType?.code ?? 'PRO',
            cycle: state.cycle?.code)
        : const <Formation>[];
    if (!mounted) return;
    setState(() {
      _nearby = nearby;
      _status = values[0] ?? 'aucun';
      _name = values[1];
      _code = values[2];
      _loading = false;
    });
  }

  Future<String> _participantId(AppState state, String formateurCode) async {
    final saved = await _settings.get('participant_self_id');
    if (saved != null && saved.isNotEmpty) return saved;
    final participant = await ParticipantRepository().add(
      Participant(
        id: '',
        name: state.user?.name ?? 'Candidat',
        cycle: state.cycle?.code,
        concoursType: state.concoursType?.code ?? 'PRO',
        formateurCode: formateurCode,
        note: 'Profil candidat PRECO-POL',
      ),
      formateurCode: formateurCode,
    );
    await _settings.set('participant_self_id', participant.id);
    return participant.id;
  }

  Future<void> _request() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      _message('Saisissez le code de la session.');
      return;
    }
    setState(() => _busy = true);
    try {
      final state = context.read<AppState>();
      if (state.hasServer) {
        await FormationParticipantRepository().requestOnline(code);
        _message('Demande envoyée. Le formateur doit maintenant la valider.');
        if (mounted) Navigator.pop(context);
        return;
      }
      final formation = await FormationRepository().findByCode(code);
      if (formation == null) throw StateError('Code introuvable.');
      if (!formation.acceptsEnrollments) {
        throw StateError('Cette session n’accepte pas de nouvelles demandes.');
      }
      if (formation.concoursType != (state.concoursType?.code ?? 'PRO') ||
          (formation.cycle?.isNotEmpty == true &&
              formation.cycle != state.cycle?.code)) {
        throw StateError(
            'Cette session ne correspond pas à votre concours ou cycle.');
      }
      final participantId =
          await _participantId(state, formation.formateurCode);
      await FormationParticipantRepository().requestEnrollment(
        formation: formation,
        participantId: participantId,
      );
      await _settings.saveParticipantFormation(
        formateurId: formation.formateurCode,
        formateurName: formation.name,
        formationCode: formation.code,
        status: 'demande',
      );
      _codeController.clear();
      _message('Demande envoyée. Le formateur doit maintenant la valider.');
      await _load();
    } catch (error) {
      _message(error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final participantId = await _settings.get('participant_self_id');
    final code = await _settings.participantFormationCode();
    if (participantId == null || code == null) return;
    final formation = await FormationRepository().findByCode(code);
    if (formation != null) {
      await FormationParticipantRepository().remove(
        formationId: formation.id,
        participantId: participantId,
      );
    }
    await _settings.clearParticipantFormation();
    _message('Demande annulée. Votre parcours candidat reste inchangé.');
    await _load();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  String get _label => switch (_status) {
        'demande' => 'En attente de validation',
        'accepte' => 'Inscription validée',
        'actif' => 'Accès actif',
        'suspendu' => 'Accès suspendu',
        'refuse' => 'Demande refusée',
        _ => 'Aucune session',
      };

  bool get _hasRequest => (_code ?? '').isNotEmpty && _status != 'refuse';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Formation encadrée')),
      backgroundColor: AppTheme.surface,
      body: PageBody.narrow(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _intro(),
                    const SizedBox(height: 18),
                    if (state.hasServer && state.account == null)
                      const AccountNeeded(
                          message:
                              'Pour rejoindre une session, il faut un compte. '
                              'Vos résultats actuels y seront rattachés.')
                    else if (!state.hasServer && _hasRequest)
                      _requestCard()
                    else
                      _codeForm(),
                  ],
                )),
    );
  }

  Widget _intro() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          'Une session encadrée complète l’autoformation. Elle est liée à votre concours et votre cycle, puis validée par un formateur.',
          style: TextStyle(height: 1.45),
        ),
      );

  Widget _requestCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_label,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary)),
              const SizedBox(height: 12),
              Text(_name ?? 'Session'),
              Text('Code : ${_code ?? '·'}',
                  style: TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _busy ? null : _cancel,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Annuler la demande'),
              ),
            ],
          ),
        ),
      );

  Widget _codeForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Demander l’accès',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Code de session',
              hintText: 'FORM-XXXX-XXXX',
              prefixIcon: Icon(Icons.key_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          for (final formation in _nearby)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ActionChip(
                label: Text('${formation.name} · ${formation.code}'),
                onPressed: () => _codeController.text = formation.code,
              ),
            ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _request,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send_outlined),
            label: Text(_busy ? 'Envoi...' : 'Envoyer ma demande'),
          ),
        ],
      );
}
