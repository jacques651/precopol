import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_database.dart';
import '../data/repositories/formation_participant_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/payment_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../models/formation.dart';
import '../models/participant.dart';
import '../models/payment.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';
import '../widgets/scoped_title.dart';

/// Gestion des paiements et de l'accès aux formations.
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key, this.formation});

  /// Limite la liste aux inscrits de cette formation.
  final Formation? formation;

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  final _repo = PaymentRepository();
  final _settings = SettingsRepository();
  List<Payment> _list = [];
  double _paid = 0, _total = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final state = context.read<AppState>();
    late final List<Payment> l;
    late final ({double paid, double total}) t;

    final formation = widget.formation;
    if (formation != null) {
      l = await _repo.allForFormation(formation.id);
      final enrolled =
          await FormationParticipantRepository().participantsOf(formation.id);
      t = PaymentRepository.formationTotals(
          l, formation.feeAmount, enrolled.length);
    } else if (state.isAdmin) {
      l = await _repo.all();
      t = await _repo.totals();
    } else {
      final formateurCode = await _settings.currentFormateurCode();

      if (formateurCode == null || formateurCode.trim().isEmpty) {
        l = const [];
        t = (paid: 0.0, total: 0.0);
      } else {
        l = await _repo.allForFormateurCode(
          formateurCode,
        );
        t = await _repo.totalsForFormateurCode(
          formateurCode,
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _list = l;
      _paid = t.paid;
      _total = t.total;
      _loading = false;
    });
  }

  Future<void> _edit({Payment? p}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentForm(payment: p, formation: widget.formation),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Payment p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Supprimer'),
        content: Text('Supprimer le paiement de « ${p.participantName} » ?'),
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
      _load();
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'PAYE':
        return AppTheme.success;
      case 'PARTIEL':
        return AppTheme.warning;
      default:
        return AppTheme.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final remaining = (_total - _paid).clamp(0.0, double.infinity);
    final progress = _total > 0 ? (_paid / _total).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar:
          AppBar(title: ScopedTitle('Paiements', formation: widget.formation)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Nouveau'),
      ),
      body: PageBody(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.all(12),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: AppTheme.heroGradient,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.shadow,
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Paiements et accès formation',
                            style: TextStyle(
                              color: AppTheme.onFill,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Le statut du règlement active ou suspend automatiquement l’accès du participant.',
                            style: TextStyle(
                              color: AppTheme.onFill.withValues(alpha: 0.82),
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _stat(
                                  '${_paid.toStringAsFixed(0)} F', 'Encaissé'),
                              _stat('${remaining.toStringAsFixed(0)} F',
                                  'Reste dû'),
                              _stat(
                                  '${_total.toStringAsFixed(0)} F', 'Attendu'),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              backgroundColor:
                                  AppTheme.onFill.withValues(alpha: 0.14),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppTheme.frameAccent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _list.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'Aucun paiement enregistré.\nAppuyez sur « Nouveau ».',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: AppTheme.muted),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                              itemCount: _list.length,
                              itemBuilder: (_, i) {
                                final p = _list[i];
                                return _paymentCard(p);
                              },
                            ),
                    ),
                  ],
                )),
    );
  }

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style: const TextStyle(
                    color: AppTheme.onFill,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
            Text(label,
                style:
                    const TextStyle(color: AppTheme.onFillMuted, fontSize: 12)),
          ],
        ),
      );

  Widget _paymentCard(Payment p) {
    final remaining =
        (p.expectedAmount > 0 ? p.expectedAmount - p.amount : 0).clamp(
      0.0,
      double.infinity,
    );
    final subtitle = [
      if ((p.period ?? '').isNotEmpty) p.period!,
      if ((p.method ?? '').isNotEmpty) p.method!,
    ].join(' • ');
    final color = _statusColor(p.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => _edit(p: p),
          onLongPress: () => _delete(p),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.15),
                  AppTheme.card,
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: color.withValues(alpha: 0.16),
              ),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.payments_outlined,
                    color: color,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.participantName,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppTheme.ink,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: AppTheme.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _miniBadge(
                            label: 'Payé ${p.amount.toStringAsFixed(0)} F',
                            color: color,
                          ),
                          _miniBadge(
                            label:
                                'Attendu ${p.expectedAmount.toStringAsFixed(0)} F',
                            color: AppTheme.primary,
                          ),
                          if (remaining > 0)
                            _miniBadge(
                              label: 'Reste ${remaining.toStringAsFixed(0)} F',
                              color: AppTheme.warning,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        p.statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${p.amount.toStringAsFixed(0)} F',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniBadge({
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PaymentForm extends StatefulWidget {
  final Payment? payment;
  final Formation? formation;
  const _PaymentForm({this.payment, this.formation});

  @override
  State<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends State<_PaymentForm> {
  final _repo = PaymentRepository();
  final _participants = ParticipantRepository();
  final _settings = SettingsRepository();
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _expected;
  late final TextEditingController _period;
  late final TextEditingController _note;
  String _method = 'Espèces';
  String _status = 'PAYE';
  String? _participantId;

  /// Participant du paiement, absent de la liste proposée.
  String? _formerId;
  String? _formationId;
  List<Participant> _people = [];
  List<Map<String, dynamic>> _formations = [];
  bool _saving = false;

  static const _methods = [
    'Espèces',
    'Orange Money',
    'Moov Money',
    'Virement',
    'Autre'
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.payment;
    _name = TextEditingController(text: p?.participantName ?? '');
    _amount = TextEditingController(
        text: p == null ? '' : p.amount.toStringAsFixed(0));
    _expected = TextEditingController(
      text: p == null
          ? ''
          : (p.expectedAmount > 0 ? p.expectedAmount : p.amount)
              .toStringAsFixed(0),
    );
    _period = TextEditingController(text: p?.period ?? '');
    _note = TextEditingController(text: p?.note ?? '');
    _method = p?.method ?? 'Espèces';
    if (!_methods.contains(_method)) _method = 'Autre';
    _status = p?.status ?? 'PAYE';
    _participantId = p?.participantId;
    _formationId = p?.formationId ?? widget.formation?.id;
    _loadPeople();
  }

  Future<void> _loadPeople() async {
    final state = context.read<AppState>();
    late final List<Participant> l;

    final formation = widget.formation;
    if (formation != null) {
      l = await FormationParticipantRepository().participantsOf(formation.id);
    } else if (state.isAdmin) {
      l = await _participants.all();
    } else {
      final formateurCode = await _settings.currentFormateurCode();

      if (formateurCode == null || formateurCode.trim().isEmpty) {
        l = const [];
      } else {
        l = await _participants.allForFormateurCode(
          formateurCode,
        );
      }
    }

    if (!mounted) return;

    setState(() {
      // Un ancien inscrit reste sur ses propres paiements.
      if (l.every((person) => person.id != _participantId)) {
        _formerId = _participantId;
      }
      _people = l;
    });

    if (_participantId != null && _participantId!.trim().isNotEmpty) {
      await _loadFormationsForParticipant(
        _participantId!,
        preferredFormationId: _formationId,
      );
    }
  }

  Future<void> _loadFormationsForParticipant(
    String participantId, {
    String? preferredFormationId,
  }) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT
        f.id,
        f.name,
        f.fee_amount,
        fp.access_status
      FROM formation_participants fp
      INNER JOIN formations f
        ON f.id = fp.formation_id
      WHERE fp.participant_id = ?
        AND fp.status = 'active'
      ORDER BY f.name COLLATE NOCASE ASC
      ''',
      [participantId],
    );

    if (!mounted) return;

    String? selected = preferredFormationId;

    final selectedExists = rows.any(
      (formation) => formation['id'].toString() == selected,
    );

    if (!selectedExists) {
      selected = rows.length == 1 ? rows.first['id'].toString() : null;
    }

    setState(() {
      _formations = rows;
      _formationId = selected;
    });

    if (selected != null) {
      _applyFormationDefaults(selected);
    }
  }

  void _applyFormationDefaults(String formationId) {
    Map<String, dynamic>? selected;

    for (final formation in _formations) {
      if (formation['id'].toString() == formationId) {
        selected = formation;
        break;
      }
    }

    if (selected == null) {
      return;
    }

    final fee = (selected['fee_amount'] as num?)?.toDouble() ?? 0;
    final name = (selected['name'] ?? '').toString();

    if (name.isNotEmpty && _period.text.trim().isEmpty) {
      _period.text = name;
    }

    if (fee > 0 &&
        (double.tryParse(_expected.text.trim().replaceAll(',', '.')) ?? 0) <=
            0) {
      _expected.text = fee.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _expected.dispose();
    _period.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final base = widget.payment;
    final state = context.read<AppState>();
    final formateurCode =
        state.isAdmin ? null : await _settings.currentFormateurCode();
    final selectedFormation =
        _formations.cast<Map<String, dynamic>?>().firstWhere(
              (formation) => formation?['id'].toString() == _formationId,
              orElse: () => null,
            );
    final formationFee =
        (selectedFormation?['fee_amount'] as num?)?.toDouble() ?? 0;
    final formationName = (selectedFormation?['name'] ?? '').toString();
    var paid = double.tryParse(_amount.text.trim().replaceAll(',', '.')) ?? 0;
    var expected =
        double.tryParse(_expected.text.trim().replaceAll(',', '.')) ?? 0;

    if (_participantId != null &&
        _participantId!.trim().isNotEmpty &&
        _formations.isNotEmpty &&
        (_formationId == null || _formationId!.trim().isEmpty)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Sélectionnez la formation liée au paiement pour gérer l’accès.',
          ),
        ),
      );
      setState(() => _saving = false);
      return;
    }

    if (expected <= 0 && formationFee > 0) {
      expected = formationFee;
    }

    if (_status == 'DU') {
      paid = 0;
    } else if (_status == 'PAYE') {
      if (expected <= 0) {
        expected = paid;
      }
      if (paid <= 0) {
        paid = expected;
      }
    } else if (expected <= 0) {
      expected = paid;
    }

    if (expected > 0 && paid > expected) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Le montant payé ne peut pas dépasser le montant attendu.'),
        ),
      );
      setState(() => _saving = false);
      return;
    }

    final pay = Payment(
      id: base?.id ?? '',
      participantId: _participantId,
      participantName: _name.text.trim(),
      amount: paid,
      expectedAmount: expected > 0 ? expected : paid,
      formationId: _formationId,
      formateurCode: formateurCode ?? base?.formateurCode,
      method: _method,
      status: _status,
      period:
          _period.text.trim().isNotEmpty ? _period.text.trim() : formationName,
      note: _note.text.trim(),
      paidAt:
          paid > 0 ? (base?.paidAt ?? DateTime.now().toIso8601String()) : null,
      createdAt: base?.createdAt,
    );
    if (base == null) {
      await _repo.add(
        pay,
        formateurCode: formateurCode,
      );
    } else {
      await _repo.update(pay);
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
              Text(widget.payment == null ? 'Nouveau paiement' : 'Modifier',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppTheme.accent.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      color: AppTheme.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Le statut du paiement pilote désormais l’accès à la formation liée. '
                        'Un paiement “Dû” suspend l’accès, un paiement “Partiel” ou “Payé” l’active.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.primary,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (_people.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: _participantId,
                  isExpanded: true,
                  // Le paiement ouvre l'accès de cette personne.
                  validator: (value) =>
                      widget.formation != null && value == null
                          ? 'Choisissez le participant'
                          : null,
                  decoration: InputDecoration(
                      labelText: widget.formation == null
                          ? 'Participant (facultatif)'
                          : 'Participant',
                      border: const OutlineInputBorder()),
                  items: [
                    if (widget.formation == null)
                      const DropdownMenuItem(
                          value: null, child: Text('Saisir manuellement')),
                    if (_formerId != null)
                      DropdownMenuItem(
                          value: _formerId,
                          child: Text(widget.payment!.participantName)),
                    ..._people.map((p) =>
                        DropdownMenuItem(value: p.id, child: Text(p.name))),
                  ],
                  onChanged: (v) async {
                    setState(() {
                      _participantId = v;
                      _formationId = widget.formation?.id;
                      _formations = [];
                      if (v != null) {
                        _name.text = _people
                            .firstWhere((p) => p.id == v,
                                orElse: () => Participant(
                                    id: v,
                                    name: widget.payment!.participantName))
                            .name;
                      }
                    });

                    if (v != null && v.trim().isNotEmpty) {
                      await _loadFormationsForParticipant(v,
                          preferredFormationId: _formationId);
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (_participantId != null && _formations.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  initialValue: _formationId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Formation liée au paiement',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  items: _formations.map((formation) {
                    final fee =
                        (formation['fee_amount'] as num?)?.toDouble() ?? 0;
                    final access =
                        (formation['access_status'] ?? 'active').toString();
                    return DropdownMenuItem(
                      value: formation['id'].toString(),
                      child: Text(
                        '${formation['name']}'
                        '${fee > 0 ? ' • ${fee.toStringAsFixed(0)} F' : ' • Gratuit'}'
                        ' • ${access == 'active' ? 'accès actif' : 'accès suspendu'}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) {
                    setState(() => _formationId = v);
                    if (v != null) {
                      _applyFormationDefaults(v);
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Nom du participant',
                    border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Montant payé (FCFA)',
                    border: OutlineInputBorder()),
                validator: (v) =>
                    (double.tryParse((v ?? '').replaceAll(',', '.')) == null)
                        ? 'Montant invalide'
                        : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _expected,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Montant attendu (FCFA)',
                    border: OutlineInputBorder()),
                validator: (v) =>
                    (double.tryParse((v ?? '').replaceAll(',', '.')) == null)
                        ? 'Montant invalide'
                        : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _method,
                decoration: const InputDecoration(
                    labelText: 'Moyen de paiement',
                    border: OutlineInputBorder()),
                items: _methods
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setState(() => _method = v ?? _method),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(
                    labelText: 'Statut', border: OutlineInputBorder()),
                items: Payment.statuses.entries
                    .map((e) =>
                        DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _status = v ?? _status),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _period,
                decoration: const InputDecoration(
                    labelText: 'Période (ex. Session 2026)',
                    border: OutlineInputBorder()),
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
              const SizedBox(height: 16),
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
