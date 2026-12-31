import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/enums.dart';
import '../models/formation.dart';
import '../models/participant.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/scoped_title.dart';

/// Gestion (CRUD) des participants d'un formateur.
class ParticipantsScreen extends StatefulWidget {
  const ParticipantsScreen({super.key, this.formation});

  /// Limite la liste aux inscrits de cette formation.
  final Formation? formation;

  @override
  State<ParticipantsScreen> createState() => _ParticipantsScreenState();
}

class _ParticipantsScreenState extends State<ParticipantsScreen> {
  final _repo = ParticipantRepository();
  final _settings = SettingsRepository();
  List<Participant> _list = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    late final List<Participant> l;

    final formation = widget.formation;
    if (formation != null) {
      l = await FormationParticipantRepository().participantsOf(formation.id);
    } else if (state.isAdmin) {
      l = await _repo.all();
    } else {
      final formateurCode = await _settings.currentFormateurCode();

      if (formateurCode == null || formateurCode.trim().isEmpty) {
        l = const [];
      } else {
        l = await _repo.allForFormateurCode(
          formateurCode,
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _list = l;
      _loading = false;
    });
  }

  List<Participant> get _filtered {
    if (_query.trim().isEmpty) return _list;
    final q = _query.toLowerCase();
    return _list
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            (p.groupe ?? '').toLowerCase().contains(q) ||
            (p.phone ?? '').contains(q))
        .toList();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _edit({Participant? p}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ParticipantForm(participant: p),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Participant p) async {
    if (await _repo.isEnrolledOnline(p.id)) {
      _snack('Retirez d\'abord son inscription dans « Mes formations », '
          'bouton « Demandes ».');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('Supprimer « ${p.name} » ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok == true) {
      await _repo.delete(p.id);
      _snack('Participant supprimé.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
          title: ScopedTitle('Participants', formation: widget.formation)),
      // On entre dans une formation par une demande, pas par cette liste.
      floatingActionButton: widget.formation != null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Ajouter'),
            ),
      body: PageBody(
          child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Rechercher un participant…',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _list.isEmpty
                                ? widget.formation != null
                                    ? 'Aucun inscrit pour le moment. Validez les '
                                        'demandes depuis « Mes formations ».'
                                    : 'Aucun participant.\nAppuyez sur « Ajouter ».'
                                : 'Aucun résultat.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.muted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                        itemCount: _filtered.length,
                        itemBuilder: (_, i) => _card(_filtered[i]),
                      ),
          ),
        ],
      )),
    );
  }

  Widget _card(Participant p) {
    final sub = [
      if ((p.groupe ?? '').isNotEmpty) p.groupe!,
      if ((p.phone ?? '').isNotEmpty) p.phone!,
      if ((p.cycle ?? '').isNotEmpty) CycleX.fromCode(p.cycle!).label,
    ].join(' · ');
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.primary.withValues(alpha: 0.1),
          child: Text(
            p.name.isNotEmpty ? p.name[0].toUpperCase() : '?',
            style:
                TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700),
          ),
        ),
        title: Row(
          children: [
            Expanded(
                child: Text(p.name,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            if (p.admitted)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('Admis',
                    style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.success,
                        fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        subtitle: sub.isEmpty ? null : Text(sub),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'edit') _edit(p: p);
            if (v == 'delete') _delete(p);
            if (v == 'admis') {
              await _repo.setAdmitted(p.id, !p.admitted,
                  rankLabel: p.admitted ? null : p.rankLabel);
              if (mounted) await _load();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Modifier')),
            PopupMenuItem(
                value: 'admis',
                child: Text(
                    p.admitted ? 'Retirer des admis' : 'Marquer comme admis')),
            if (widget.formation == null)
              const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
          ],
        ),
        onTap: () => _edit(p: p),
      ),
    );
  }
}

/// Formulaire d'ajout / édition d'un participant.
class _ParticipantForm extends StatefulWidget {
  final Participant? participant;
  const _ParticipantForm({this.participant});

  @override
  State<_ParticipantForm> createState() => _ParticipantFormState();
}

class _ParticipantFormState extends State<_ParticipantForm> {
  final _repo = ParticipantRepository();
  final _settings = SettingsRepository();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _groupe;
  late final TextEditingController _note;
  ConcoursType _type = ConcoursType.professionnel;
  Cycle _cycle = Cycle.officier;
  bool _admitted = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.participant;
    _name = TextEditingController(text: p?.name ?? '');
    _phone = TextEditingController(text: p?.phone ?? '');
    _email = TextEditingController(text: p?.email ?? '');
    _groupe = TextEditingController(text: p?.groupe ?? '');
    _note = TextEditingController(text: p?.note ?? '');
    _type = ConcoursTypeX.fromCode(p?.concoursType ?? 'PRO');
    _cycle = p?.cycle != null ? CycleX.fromCode(p!.cycle!) : Cycle.officier;
    if (!_type.corps.contains(_cycle)) _cycle = _type.corps.first;
    _admitted = p?.admitted ?? false;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _groupe.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final base = widget.participant;
    final p = Participant(
      id: base?.id ?? '',
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      cycle: _cycle.code,
      concoursType: _type.code,
      formateurCode: base?.formateurCode,
      groupe: _groupe.text.trim(),
      note: _note.text.trim(),
      admitted: _admitted,
      rankLabel: base?.rankLabel,
      createdAt: base?.createdAt,
    );
    if (base == null) {
      final state = context.read<AppState>();
      final formateurCode =
          state.isAdmin ? null : await _settings.currentFormateurCode();
      await _repo.add(
        p,
        formateurCode: formateurCode,
      );
    } else {
      await _repo.update(p);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, scroll) => Form(
          key: _formKey,
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                  widget.participant == null
                      ? 'Nouveau participant'
                      : 'Modifier le participant',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Nom et prénom', border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'Téléphone', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'E-mail (facultatif)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _groupe,
                decoration: const InputDecoration(
                    labelText: 'Groupe / classe', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ConcoursType>(
                initialValue: _type,
                decoration: const InputDecoration(
                    labelText: 'Type de concours',
                    border: OutlineInputBorder()),
                items: ConcoursType.values
                    .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.label)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _type = v ?? _type;
                  if (!_type.corps.contains(_cycle)) _cycle = _type.corps.first;
                }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Cycle>(
                initialValue: _cycle,
                decoration: const InputDecoration(
                    labelText: 'Corps visé', border: OutlineInputBorder()),
                items: _type.corps
                    .map(
                        (c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) => setState(() => _cycle = v ?? _cycle),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                    labelText: 'Note (facultatif)',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Admis au concours'),
                value: _admitted,
                onChanged: (v) => setState(() => _admitted = v),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50)),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppTheme.onFill))
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
                onPressed: _saving ? null : _save,
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
