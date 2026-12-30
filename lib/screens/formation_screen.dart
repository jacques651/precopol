import '../utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../data/app_database.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// ===============================================================
/// ECRAN DE GESTION DES FORMATIONS
/// ===============================================================
///
/// Gestion réelle des tables :
///
/// formations
/// formation_participants
/// participants
/// payments
///
/// Un participant peut appartenir à plusieurs formations.
///
/// Un formateur peut créer plusieurs formations.
/// Chaque formation possède son propre code.
///
/// ===============================================================

class FormationScreen extends StatefulWidget {
  const FormationScreen({super.key});

  @override
  State<FormationScreen> createState() => _FormationScreenState();
}

class _FormationScreenState extends State<FormationScreen> {
  // ===============================================================
  // CONTROLEURS
  // ===============================================================

  final TextEditingController _searchController = TextEditingController();

  final TextEditingController _nameController = TextEditingController();

  final TextEditingController _phoneController = TextEditingController();

  final TextEditingController _emailController = TextEditingController();

  final TextEditingController _formationNameController =
      TextEditingController();

  final TextEditingController _formationDescriptionController =
      TextEditingController();

  final TextEditingController _formationCodeController =
      TextEditingController();

  final TextEditingController _formationFeeController = TextEditingController();

  final TextEditingController _groupController = TextEditingController();

  final TextEditingController _amountController = TextEditingController();

  final TextEditingController _paidController = TextEditingController();

  final TextEditingController _noteController = TextEditingController();

  // ===============================================================
  // ETAT
  // ===============================================================

  bool _loading = true;
  bool _loadingFormations = true;

  String _selectedStatus = 'EN_ATTENTE';

  String? _selectedFormationId;

  String _formateurCode = 'ADMIN';

  List<Map<String, dynamic>> _participants = [];

  List<Map<String, dynamic>> _formations = [];

  // ===============================================================
  // INITIALISATION
  // ===============================================================

  @override
  void initState() {
    super.initState();

    _searchController.addListener(_onSearchChanged);

    _initialize();
  }

  Future<void> _initialize() async {
    await _loadFormateurCode();
    await _loadFormations();
    await _loadParticipants();
  }

  @override
  void dispose() {
    _searchController.dispose();

    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();

    _formationNameController.dispose();
    _formationDescriptionController.dispose();
    _formationCodeController.dispose();
    _formationFeeController.dispose();

    _groupController.dispose();

    _amountController.dispose();
    _paidController.dispose();

    _noteController.dispose();

    super.dispose();
  }

  // ===============================================================
  // CODE FORMATEUR
  // ===============================================================

  Future<void> _loadFormateurCode() async {
    try {
      final db = await AppDatabase.instance.database;

      final rows = await db.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: ['current_formateur_code'],
        limit: 1,
      );

      if (rows.isNotEmpty) {
        final value = rows.first['value'];

        if (value != null && value.toString().trim().isNotEmpty) {
          _formateurCode = value.toString().trim();
        }
      }
    } catch (error, stackTrace) {
      logRecoverableError('formation_screen', error, stackTrace);
      _formateurCode = 'ADMIN';
    }
  }

  // ===============================================================
  // FORMATIONS
  // ===============================================================

  Future<void> _loadFormations() async {
    if (mounted) {
      setState(() {
        _loadingFormations = true;
      });
    }

    try {
      final db = await AppDatabase.instance.database;

      final rows = await db.query(
        'formations',
        where: 'formateur_code = ? AND active = 1',
        whereArgs: [_formateurCode],
        orderBy: 'created_at DESC',
      );

      if (!mounted) return;

      setState(() {
        _formations = rows;
        _loadingFormations = false;

        if (_selectedFormationId != null &&
            !_formations.any(
              (e) => e['id'].toString() == _selectedFormationId,
            )) {
          _selectedFormationId = null;
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingFormations = false;
      });

      _showError(
        'Erreur lors du chargement des formations : $e',
      );
    }
  }

  // ===============================================================
  // CREER UNE FORMATION
  // ===============================================================

  Future<void> _createFormation() async {
    _formationNameController.clear();
    _formationDescriptionController.clear();
    _formationFeeController.clear();
    _formationCodeController.text = _generateFormationCode();

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _buildCreateFormationForm();
      },
    );

    if (result == true) {
      await _loadFormations();
    }
  }

  // ===============================================================
  // CODE FORMATION
  // ===============================================================

  String _generateFormationCode() {
    final now = DateTime.now();

    final year = now.year.toString();

    final month = now.month.toString().padLeft(2, '0');

    final day = now.day.toString().padLeft(2, '0');

    final random = now.millisecondsSinceEpoch.toString().substring(7);

    return 'FORM-$year$month$day-$random';
  }

  // ===============================================================
  // FORMULAIRE CREATION FORMATION
  // ===============================================================

  Widget _buildCreateFormationForm() {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 45,
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.school_outlined,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Créer une formation',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextField(
                    controller: _formationNameController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la formation *',
                      hintText: 'Ex : Formation des formateurs',
                      prefixIcon: Icon(Icons.school),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _formationCodeController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Code de la formation *',
                      prefixIcon: Icon(Icons.qr_code),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _formationDescriptionController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      prefixIcon: Icon(Icons.description),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _formationFeeController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Tarif de la formation',
                      hintText: '0 pour un accès gratuit',
                      suffixText: 'FCFA',
                      prefixIcon: Icon(Icons.payments_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    readOnly: true,
                    controller: TextEditingController(
                      text: _formateurCode,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Formateur responsable',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    false,
                  ),
                  child: const Text('Annuler'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saveFormation,
                  icon: const Icon(Icons.save),
                  label: const Text('Créer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // ENREGISTRER FORMATION
  // ===============================================================

  Future<void> _saveFormation() async {
    final name = _formationNameController.text.trim();

    final code = _formationCodeController.text.trim();

    final description = _formationDescriptionController.text.trim();
    final fee = _parseAmount(
      _formationFeeController.text,
    );

    if (name.isEmpty) {
      _showError(
        'Le nom de la formation est obligatoire.',
      );
      return;
    }

    if (code.isEmpty) {
      _showError(
        'Le code de la formation est obligatoire.',
      );
      return;
    }

    try {
      final db = await AppDatabase.instance.database;

      final existing = await db.query(
        'formations',
        where: 'code = ?',
        whereArgs: [code],
        limit: 1,
      );

      if (existing.isNotEmpty) {
        _showError(
          'Ce code de formation existe déjà.',
        );
        return;
      }

      final id = DateTime.now().microsecondsSinceEpoch.toString();

      final now = DateTime.now().toIso8601String();

      await db.insert(
        'formations',
        {
          'id': id,
          'formateur_code': _formateurCode,
          'code': code,
          'name': name,
          'description': description.isEmpty ? null : description,
          'fee_amount': fee,
          'cycle': null,
          'concours_type': 'PRO',
          'active': 1,
          'created_at': now,
        },
      );

      if (!mounted) return;

      Navigator.pop(context, true);

      _showSuccess(
        'Formation créée avec succès.',
      );
    } catch (e) {
      _showError(
        'Impossible de créer la formation : $e',
      );
    }
  }

  // ===============================================================
  // SUPPRESSION FORMATION
  // ===============================================================

  Future<void> _deleteFormation(
    Map<String, dynamic> formation,
  ) async {
    final name = (formation['name'] ?? '').toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Supprimer la formation'),
          content: Text(
            'Voulez-vous supprimer la formation\n'
            '« $name » ?\n\n'
            'Les participants ne seront pas supprimés. '
            'Ils seront simplement retirés de cette formation.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                false,
              ),
              child: const Text('Annuler'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill,
              ),
              onPressed: () => Navigator.pop(
                context,
                true,
              ),
              child: const Text('Supprimer'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      final db = await AppDatabase.instance.database;

      await db.update(
        'formations',
        {
          'active': 0,
        },
        where: 'id = ?',
        whereArgs: [
          formation['id'].toString(),
        ],
      );

      await _loadFormations();
      await _loadParticipants();

      _showSuccess(
        'Formation supprimée.',
      );
    } catch (e) {
      _showError(
        'Erreur lors de la suppression : $e',
      );
    }
  }

  // ===============================================================
  // PARTICIPANTS
  // ===============================================================

  Future<void> _loadParticipants() async {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }

    try {
      final db = await AppDatabase.instance.database;

      final rows = await db.rawQuery(
        '''
        SELECT
          p.*,

          GROUP_CONCAT(
            DISTINCT f.name
          ) AS formations_names,

          GROUP_CONCAT(
            DISTINCT f.id
          ) AS formations_ids

        FROM participants p

        INNER JOIN formation_participants fp
          ON fp.participant_id = p.id

        INNER JOIN formations f
          ON f.id = fp.formation_id

        WHERE f.formateur_code = ?
          AND f.active = 1
          AND fp.status = 'active'

        GROUP BY p.id

        ORDER BY p.created_at DESC
        ''',
        [_formateurCode],
      );

      if (!mounted) return;

      setState(() {
        _participants = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
      });

      _showError(
        'Erreur lors du chargement des participants : $e',
      );
    }
  }

  // ===============================================================
  // RECHERCHE
  // ===============================================================

  void _onSearchChanged() {
    if (!mounted) return;

    setState(() {});
  }

  List<Map<String, dynamic>> get _filteredParticipants {
    final query = _searchController.text.trim().toLowerCase();

    if (query.isEmpty) {
      return _participants;
    }

    return _participants.where(
      (participant) {
        final name = (participant['name'] ?? '').toString().toLowerCase();

        final phone = (participant['phone'] ?? '').toString().toLowerCase();

        final email = (participant['email'] ?? '').toString().toLowerCase();

        final formations =
            (participant['formations_names'] ?? '').toString().toLowerCase();

        return name.contains(query) ||
            phone.contains(query) ||
            email.contains(query) ||
            formations.contains(query);
      },
    ).toList();
  }

  // ===============================================================
  // AJOUT PARTICIPANT
  // ===============================================================

  Future<void> _addParticipant() async {
    _clearForm();

    await _loadFormations();
    if (!mounted) return;

    if (_formations.isEmpty) {
      _showError(
        'Vous devez d’abord créer une formation.',
      );

      await _createFormation();

      return;
    }

    _selectedFormationId = _formations.first['id'].toString();

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _buildParticipantForm();
      },
    );

    if (result == true) {
      await _loadParticipants();
    }
  }

  // ===============================================================
  // FORMULAIRE PARTICIPANT
  // ===============================================================

  Widget _buildParticipantForm() {
    return StatefulBuilder(
      builder: (
        context,
        setLocalState,
      ) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.94,
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          decoration: BoxDecoration(
            color: AppTheme.card,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(24),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 45,
                height: 5,
                decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(
                    10,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(
                      10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(
                        alpha: 0.1,
                      ),
                      borderRadius: BorderRadius.circular(
                        12,
                      ),
                    ),
                    child: Icon(
                      Icons.person_add,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Inscrire un participant',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      // FORMATION
                      DropdownButtonFormField<String>(
                        initialValue: _selectedFormationId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Formation *',
                          prefixIcon: Icon(
                            Icons.school,
                          ),
                          border: OutlineInputBorder(),
                        ),
                        items: _formations.map(
                          (formation) {
                            return DropdownMenuItem<String>(
                              value: formation['id'].toString(),
                              child: Text(
                                '${formation['name']} (${formation['code']})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        ).toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }

                          setLocalState(() {
                            _selectedFormationId = value;

                            if (_parseAmount(_amountController.text) <= 0) {
                              final defaultFee =
                                  _getSelectedFormationFeeAmount();

                              if (defaultFee > 0) {
                                _amountController.text =
                                    defaultFee.round().toString();
                              }
                            }
                          });
                        },
                      ),

                      if (_getSelectedFormationFeeAmount() > 0) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.accent.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppTheme.accent.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Text(
                            'Tarif de cette formation : '
                            '${_formatMoney(_getSelectedFormationFeeAmount())} FCFA. '
                            'Sans paiement, l’accès sera suspendu.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.primary,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(
                        height: 12,
                      ),

                      // NOM
                      TextField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Nom et prénom *',
                          prefixIcon: Icon(
                            Icons.person,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // TELEPHONE
                      TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Téléphone',
                          prefixIcon: Icon(
                            Icons.phone,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // EMAIL
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Adresse e-mail',
                          prefixIcon: Icon(
                            Icons.email_outlined,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // GROUPE
                      TextField(
                        controller: _groupController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Groupe / Session',
                          hintText: 'Ex : FORMATEURS-2026-A',
                          prefixIcon: Icon(
                            Icons.groups_outlined,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // STATUT
                      DropdownButtonFormField<String>(
                        initialValue: _selectedStatus,
                        decoration: const InputDecoration(
                          labelText: 'Statut',
                          prefixIcon: Icon(
                            Icons.flag_outlined,
                          ),
                          border: OutlineInputBorder(),
                        ),
                        items: _availableStatuses.map(
                          (status) {
                            return DropdownMenuItem<String>(
                              value: status,
                              child: Text(
                                _statusLabel(
                                  status,
                                ),
                              ),
                            );
                          },
                        ).toList(),
                        onChanged: (value) {
                          if (value == null) {
                            return;
                          }

                          setLocalState(() {
                            _selectedStatus = value;
                          });
                        },
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // MONTANTS
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Montant',
                                suffixText: 'FCFA',
                                prefixIcon: Icon(
                                  Icons.payments_outlined,
                                ),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _paidController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Payé',
                                suffixText: 'FCFA',
                                prefixIcon: Icon(
                                  Icons.account_balance_wallet_outlined,
                                ),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(
                        height: 12,
                      ),

                      // NOTE
                      TextField(
                        controller: _noteController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Observation',
                          prefixIcon: Icon(
                            Icons.notes_outlined,
                          ),
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(
                        height: 20,
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(
                        context,
                        false,
                      ),
                      child: const Text(
                        'Annuler',
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: 12,
                  ),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _saveParticipant(
                        context,
                      ),
                      icon: const Icon(
                        Icons.save,
                      ),
                      label: const Text(
                        'Enregistrer',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ===============================================================
  // ENREGISTRER PARTICIPANT
  // ===============================================================

  Future<void> _saveParticipant(
    BuildContext sheetContext,
  ) async {
    final name = _nameController.text.trim();
    final navigator = Navigator.of(sheetContext);
    final messenger = ScaffoldMessenger.of(sheetContext);

    if (name.isEmpty) {
      _showFormError(
        sheetContext,
        'Le nom et prénom sont obligatoires.',
      );
      return;
    }

    if (_selectedFormationId == null) {
      _showFormError(
        sheetContext,
        'Veuillez sélectionner une formation.',
      );
      return;
    }

    final enteredAmount = _parseAmount(
      _amountController.text,
    );

    final formationFee = _getSelectedFormationFeeAmount();

    final amount = enteredAmount > 0 ? enteredAmount : formationFee;

    final paid = _parseAmount(
      _paidController.text,
    );

    if (paid > amount && amount > 0) {
      _showFormError(
        sheetContext,
        'Le montant payé ne peut pas dépasser le montant de la formation.',
      );
      return;
    }

    final participantId = DateTime.now().microsecondsSinceEpoch.toString();

    final now = DateTime.now().toIso8601String();

    try {
      final db = await AppDatabase.instance.database;

      await db.transaction(
        (txn) async {
          // -------------------------------------------------------
          // PARTICIPANT
          // -------------------------------------------------------

          await txn.insert(
            'participants',
            {
              'id': participantId,
              'name': name,
              'phone': _phoneController.text.trim(),
              'email': _emailController.text.trim(),

              // Compatibilité avec l'ancien système.
              'cycle': 'FORMATION_FORMATEUR:${_getSelectedFormationName()}',

              'concours_type': 'FORMATEUR',
              'formateur_code': _formateurCode,

              'groupe': _groupController.text.trim(),

              'note': _buildParticipantNote(),

              'admitted': _selectedStatus == 'ADMIS' ||
                      _selectedStatus == 'EN_FORMATION'
                  ? 1
                  : 0,

              'rank_label': _selectedStatus,

              'created_at': now,
            },
          );

          // -------------------------------------------------------
          // RELATION FORMATION / PARTICIPANT
          // -------------------------------------------------------

          final relationId = '${_selectedFormationId}_$participantId';

          await txn.insert(
            'formation_participants',
            {
              'id': relationId,
              'formation_id': _selectedFormationId,
              'participant_id': participantId,
              'status': 'active',
              'access_status': _accessStatusForPayment(
                expectedAmount: amount,
                paidAmount: paid,
              ),
              'joined_at': now,
            },
          );

          // -------------------------------------------------------
          // PAIEMENT
          // -------------------------------------------------------

          if (amount > 0 || paid > 0) {
            final paymentId = '${participantId}_payment';

            final paymentStatus = _paymentStatusFor(
              expectedAmount: amount,
              paidAmount: paid,
            );

            await txn.insert(
              'payments',
              {
                'id': paymentId,
                'participant_id': participantId,
                'formation_id': _selectedFormationId,
                'participant_name': name,
                'amount': paid,
                'expected_amount': amount > 0 ? amount : paid,
                'formateur_code': _formateurCode,
                'method': '',
                'status': paymentStatus,
                'period': _getSelectedFormationName(),
                'note': 'Formation : ${_getSelectedFormationName()}',
                'paid_at': paid > 0 ? now : null,
                'created_at': now,
              },
            );
          }
        },
      );

      if (!mounted) return;

      if (navigator.mounted) {
        navigator.pop(true);
      }

      _showSuccess(
        'Participant inscrit avec succès.',
      );
    } catch (e) {
      if (messenger.mounted) {
        _showFormErrorWithMessenger(
          messenger,
          'Impossible d’enregistrer le participant.\n\n$e',
        );
      }
    }
  }

  // ===============================================================
  // NOM FORMATION SELECTIONNEE
  // ===============================================================

  String _getSelectedFormationName() {
    if (_selectedFormationId == null) {
      return '';
    }

    for (final formation in _formations) {
      if (formation['id'].toString() == _selectedFormationId) {
        return (formation['name'] ?? '').toString();
      }
    }

    return '';
  }

  double _getSelectedFormationFeeAmount() {
    if (_selectedFormationId == null) {
      return 0;
    }

    for (final formation in _formations) {
      if (formation['id'].toString() == _selectedFormationId) {
        return _toDouble(
          formation['fee_amount'],
        );
      }
    }

    return 0;
  }

  String _paymentStatusFor({
    required double expectedAmount,
    required double paidAmount,
  }) {
    if (paidAmount <= 0) {
      return expectedAmount > 0 ? 'DU' : 'PAYE';
    }

    if (expectedAmount <= 0 || paidAmount >= expectedAmount) {
      return 'PAYE';
    }

    return 'PARTIEL';
  }

  String _accessStatusForPayment({
    required double expectedAmount,
    required double paidAmount,
  }) {
    if (expectedAmount <= 0) {
      return 'active';
    }

    return paidAmount > 0 ? 'active' : 'suspended';
  }

  // ===============================================================
  // NOTE
  // ===============================================================

  String _buildParticipantNote() {
    final parts = <String>[];

    final formation = _getSelectedFormationName();

    if (formation.isNotEmpty) {
      parts.add(
        'Formation : $formation',
      );
    }

    final amount = _parseAmount(
      _amountController.text,
    );

    final effectiveAmount =
        amount > 0 ? amount : _getSelectedFormationFeeAmount();

    final paid = _parseAmount(
      _paidController.text,
    );

    if (effectiveAmount > 0) {
      parts.add(
        'Montant formation : '
        '${_formatMoney(effectiveAmount)} FCFA',
      );
    }

    if (paid > 0) {
      parts.add(
        'Montant payé : '
        '${_formatMoney(paid)} FCFA',
      );
    }

    final remaining = effectiveAmount - paid;

    if (remaining > 0) {
      parts.add(
        'Reste à payer : '
        '${_formatMoney(remaining)} FCFA',
      );
    }

    final note = _noteController.text.trim();

    if (note.isNotEmpty) {
      parts.add(
        'Observation : $note',
      );
    }

    return parts.join('\n');
  }

  // ===============================================================
  // MODIFICATION
  // ===============================================================

  Future<void> _editParticipant(
    Map<String, dynamic> participant,
  ) async {
    _nameController.text = (participant['name'] ?? '').toString();

    _phoneController.text = (participant['phone'] ?? '').toString();

    _emailController.text = (participant['email'] ?? '').toString();

    _groupController.text = (participant['groupe'] ?? '').toString();

    _noteController.text = (participant['note'] ?? '').toString();

    _selectedStatus = (participant['rank_label'] ?? 'EN_ATTENTE').toString();

    if (!_availableStatuses.contains(_selectedStatus)) {
      _selectedStatus = 'EN_ATTENTE';
    }

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _buildEditForm(
          participant,
        );
      },
    );

    if (result == true) {
      await _loadParticipants();
    }
  }

  // ===============================================================
  // STATUTS
  // ===============================================================

  List<String> get _availableStatuses => const [
        'EN_ATTENTE',
        'ADMIS',
        'EN_FORMATION',
        'REFUSE',
        'TERMINE',
      ];

  String _statusLabel(
    String status,
  ) {
    switch (status) {
      case 'active':
        return 'Accès actif';

      case 'suspended':
        return 'Accès suspendu';

      case 'removed':
        return 'Retiré';

      case 'PAYE':
        return 'Payé';

      case 'PARTIEL':
        return 'Paiement partiel';

      case 'DU':
        return 'Paiement dû';

      case 'ADMIS':
        return 'Admis';

      case 'EN_FORMATION':
        return 'En formation';

      case 'REFUSE':
        return 'Refusé';

      case 'TERMINE':
        return 'Formation terminée';

      default:
        return 'En attente';
    }
  }

  Color _statusColor(
    String status,
  ) {
    switch (status) {
      case 'active':
      case 'PAYE':
        return AppTheme.success;

      case 'PARTIEL':
        return AppTheme.accent;

      case 'suspended':
      case 'DU':
        return AppTheme.warning;

      case 'removed':
        return AppTheme.danger;

      case 'ADMIS':
        return AppTheme.success;

      case 'EN_FORMATION':
        return AppTheme.accent;

      case 'REFUSE':
        return AppTheme.danger;

      case 'TERMINE':
        return AppTheme.muted;

      default:
        return AppTheme.warning;
    }
  }

  // ===============================================================
  // FORMULAIRE MODIFICATION
  // ===============================================================

  Widget _buildEditForm(
    Map<String, dynamic> participant,
  ) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 45,
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.border,
              borderRadius: BorderRadius.circular(
                10,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Modifier le participant',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Nom et prénom',
                      prefixIcon: Icon(Icons.person),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Téléphone',
                      prefixIcon: Icon(Icons.phone),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      prefixIcon: Icon(Icons.email),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _groupController,
                    decoration: const InputDecoration(
                      labelText: 'Groupe / Session',
                      prefixIcon: Icon(Icons.groups),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedStatus,
                    decoration: const InputDecoration(
                      labelText: 'Statut',
                      prefixIcon: Icon(Icons.flag),
                      border: OutlineInputBorder(),
                    ),
                    items: _availableStatuses.map(
                      (status) {
                        return DropdownMenuItem<String>(
                          value: status,
                          child: Text(
                            _statusLabel(
                              status,
                            ),
                          ),
                        );
                      },
                    ).toList(),
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }

                      setState(() {
                        _selectedStatus = value;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _noteController,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Observation',
                      prefixIcon: Icon(Icons.notes),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    false,
                  ),
                  child: const Text(
                    'Annuler',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _updateParticipant(
                    context,
                    participant['id'].toString(),
                  ),
                  icon: const Icon(
                    Icons.save,
                  ),
                  label: const Text(
                    'Modifier',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // MISE A JOUR PARTICIPANT
  // ===============================================================

  Future<void> _updateParticipant(
    BuildContext sheetContext,
    String id,
  ) async {
    final name = _nameController.text.trim();
    final navigator = Navigator.of(sheetContext);
    final messenger = ScaffoldMessenger.of(sheetContext);

    if (name.isEmpty) {
      _showFormError(
        sheetContext,
        'Le nom est obligatoire.',
      );
      return;
    }

    try {
      final db = await AppDatabase.instance.database;

      await db.transaction(
        (txn) async {
          await txn.update(
            'participants',
            {
              'name': name,
              'phone': _phoneController.text.trim(),
              'email': _emailController.text.trim(),
              'groupe': _groupController.text.trim(),
              'note': _noteController.text.trim(),
              'admitted': _selectedStatus == 'ADMIS' ||
                      _selectedStatus == 'EN_FORMATION'
                  ? 1
                  : 0,
              'rank_label': _selectedStatus,
            },
            where: 'id = ?',
            whereArgs: [id],
          );

          await txn.update(
            'formation_participants',
            {
              'status': 'active',
            },
            where: 'participant_id = ?',
            whereArgs: [id],
          );
        },
      );

      if (!mounted) return;

      if (navigator.mounted) {
        navigator.pop(true);
      }

      _showSuccess(
        'Participant modifié.',
      );
    } catch (e) {
      if (messenger.mounted) {
        _showFormErrorWithMessenger(
          messenger,
          'Erreur lors de la modification : $e',
        );
      }
    }
  }

  // ===============================================================
  // SUPPRESSION PARTICIPANT
  // ===============================================================

  Future<void> _deleteParticipant(
    Map<String, dynamic> participant,
  ) async {
    final name = (participant['name'] ?? '').toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              20,
            ),
          ),
          title: const Text(
            'Supprimer le participant',
          ),
          content: Text(
            'Voulez-vous réellement supprimer '
            '$name ?\n\n'
            'Ses paiements seront également supprimés.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(
                context,
                false,
              ),
              child: const Text(
                'Annuler',
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundBuilder: AppTheme.plainBackground,
                backgroundColor: AppTheme.dangerFill,
              ),
              onPressed: () => Navigator.pop(
                context,
                true,
              ),
              child: const Text(
                'Supprimer',
              ),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      final db = await AppDatabase.instance.database;

      final id = participant['id'].toString();

      await db.transaction(
        (txn) async {
          await txn.delete(
            'payments',
            where: 'participant_id = ?',
            whereArgs: [id],
          );

          await txn.delete(
            'formation_participants',
            where: 'participant_id = ?',
            whereArgs: [id],
          );

          await txn.delete(
            'participants',
            where: 'id = ?',
            whereArgs: [id],
          );
        },
      );

      await _loadParticipants();

      _showSuccess(
        'Participant supprimé.',
      );
    } catch (e) {
      _showError(
        'Erreur lors de la suppression : $e',
      );
    }
  }

  // ===============================================================
  // DETAILS
  // ===============================================================

  Future<void> _showParticipantDetails(
    Map<String, dynamic> participant,
  ) async {
    final id = participant['id'].toString();

    final db = await AppDatabase.instance.database;

    final payments = await db.query(
      'payments',
      where: 'participant_id = ?',
      whereArgs: [id],
      orderBy: 'created_at DESC',
    );

    final formations = await db.rawQuery(
      '''
      SELECT
        f.name,
        f.code,
        fp.status,
        fp.access_status,
        fp.joined_at
      FROM formation_participants fp
      INNER JOIN formations f
        ON f.id = fp.formation_id
      WHERE fp.participant_id = ?
      ORDER BY fp.joined_at DESC
      ''',
      [id],
    );

    if (!mounted) return;

    final name = (participant['name'] ?? '').toString();

    final status = (participant['rank_label'] ?? 'EN_ATTENTE').toString();

    double totalPaid = 0;

    for (final payment in payments) {
      totalPaid += _toDouble(
        payment['amount'],
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.88,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.card,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 45,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(
                      10,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppTheme.fill,
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        color: AppTheme.onFill,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(
                    width: 12,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                        Text(
                          'Participant',
                          style: TextStyle(
                            color: AppTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _detailRow(
                Icons.phone,
                'Téléphone',
                (participant['phone'] ?? 'Non renseigné').toString(),
              ),
              _detailRow(
                Icons.email,
                'E-mail',
                (participant['email'] ?? 'Non renseigné').toString(),
              ),
              _detailRow(
                Icons.groups,
                'Groupe',
                (participant['groupe'] ?? 'Non renseigné').toString(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text(
                    'Statut : ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  _buildStatusChip(
                    status,
                  ),
                ],
              ),
              const Divider(
                height: 28,
              ),
              Text(
                'Formations suivies',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (formations.isEmpty)
                const Text(
                  'Aucune formation.',
                )
              else
                ...formations.map(
                  (formation) {
                    return Card(
                      elevation: 0,
                      color: AppTheme.surfaceAlt,
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(
                            Icons.school,
                          ),
                        ),
                        title: Text(
                          (formation['name'] ?? '').toString(),
                        ),
                        subtitle: Text(
                          'Code : ${formation['code'] ?? ''}',
                        ),
                        trailing: _buildStatusChip(
                          (formation['access_status'] ?? 'active').toString(),
                        ),
                      ),
                    );
                  },
                ),
              const Divider(
                height: 28,
              ),
              Text(
                'Paiements',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Total payé : '
                '${_formatMoney(totalPaid)} FCFA',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: payments.isEmpty
                    ? Center(
                        child: Text(
                          'Aucun paiement enregistré.',
                          style: TextStyle(
                            color: AppTheme.muted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: payments.length,
                        itemBuilder: (
                          context,
                          index,
                        ) {
                          final payment = payments[index];

                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(
                                Icons.payments,
                              ),
                            ),
                            title: Text(
                              '${_formatMoney(
                                _toDouble(
                                  payment['amount'],
                                ),
                              )} FCFA',
                            ),
                            subtitle: Text(
                              '${payment['status'] ?? ''}'
                              '${payment['period'] != null ? ' · ${payment['period']}' : ''}',
                            ),
                          );
                        },
                      ),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(
                    context,
                  ),
                  child: const Text(
                    'Fermer',
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ===============================================================
  // DETAIL ROW
  // ===============================================================

  Widget _detailRow(
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 5,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 19,
            color: AppTheme.accent,
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 85,
            child: Text(
              label,
              style: TextStyle(
                color: AppTheme.muted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // CARTE PARTICIPANT
  // ===============================================================

  Widget _buildParticipantCard(
    Map<String, dynamic> participant,
  ) {
    final name = (participant['name'] ?? '').toString();

    final phone = (participant['phone'] ?? '').toString();

    final status = (participant['rank_label'] ?? 'EN_ATTENTE').toString();

    final group = (participant['groupe'] ?? '').toString();

    final formations = (participant['formations_names'] ?? '').toString();

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(
        bottom: 10,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          18,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(
          18,
        ),
        onTap: () => _showParticipantDetails(
          participant,
        ),
        child: Padding(
          padding: const EdgeInsets.all(
            14,
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 25,
                backgroundColor: AppTheme.primary.withValues(
                  alpha: 0.1,
                ),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(
                width: 12,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      formations.isEmpty ? 'Aucune formation' : formations,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(
                      height: 5,
                    ),
                    Row(
                      children: [
                        if (phone.isNotEmpty)
                          Flexible(
                            child: Row(
                              children: [
                                Icon(
                                  Icons.phone,
                                  size: 13,
                                  color: AppTheme.muted,
                                ),
                                const SizedBox(
                                  width: 3,
                                ),
                                Flexible(
                                  child: Text(
                                    phone,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (group.isNotEmpty) ...[
                          const SizedBox(
                            width: 8,
                          ),
                          Flexible(
                            child: Row(
                              children: [
                                Icon(
                                  Icons.groups,
                                  size: 13,
                                  color: AppTheme.muted,
                                ),
                                const SizedBox(
                                  width: 3,
                                ),
                                Flexible(
                                  child: Text(
                                    group,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(
                width: 6,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildStatusChip(
                    status,
                  ),
                  const SizedBox(
                    height: 4,
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.more_vert,
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'details':
                          _showParticipantDetails(
                            participant,
                          );
                          break;

                        case 'edit':
                          _editParticipant(
                            participant,
                          );
                          break;

                        case 'delete':
                          _deleteParticipant(
                            participant,
                          );
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'details',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.visibility_outlined,
                          ),
                          title: Text(
                            'Détails',
                          ),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.edit_outlined,
                          ),
                          title: Text(
                            'Modifier',
                          ),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.delete_outline,
                            color: AppTheme.danger,
                          ),
                          title: Text(
                            'Supprimer',
                            style: TextStyle(
                              color: AppTheme.danger,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===============================================================
  // CHIP STATUT
  // ===============================================================

  Widget _buildStatusChip(
    String status,
  ) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(
          alpha: 0.1,
        ),
        borderRadius: BorderRadius.circular(
          20,
        ),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ===============================================================
  // STATISTIQUES
  // ===============================================================

  int get _total {
    return _participants.length;
  }

  int get _waiting {
    return _participants
        .where(
          (e) => e['rank_label'] == 'EN_ATTENTE',
        )
        .length;
  }

  int get _inTraining {
    return _participants
        .where(
          (e) => e['rank_label'] == 'EN_FORMATION',
        )
        .length;
  }

  int get _admitted {
    return _participants
        .where(
          (e) => e['rank_label'] == 'ADMIS',
        )
        .length;
  }

  // ===============================================================
  // BUILD
  // ===============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final list = _filteredParticipants;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppTheme.frame,
        foregroundColor: AppTheme.onFill,
        title: const Text(
          'Formations',
          style: TextStyle(
            color: AppTheme.onFill,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppTheme.onFill,
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () async {
              await _loadFormations();
              await _loadParticipants();
            },
            icon: const Icon(
              Icons.refresh,
            ),
          ),
        ],
      ),
      body: PageBody(
          child: RefreshIndicator(
        onRefresh: () async {
          await _loadFormations();
          await _loadParticipants();
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                16,
                8,
                16,
                24,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildHeader(),
                    const SizedBox(
                      height: 16,
                    ),
                    _buildFormationSelector(),
                    const SizedBox(
                      height: 16,
                    ),
                    _buildStatistics(),
                    const SizedBox(
                      height: 16,
                    ),
                    _buildSearch(),
                    const SizedBox(
                      height: 16,
                    ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(),
                ),
              )
            else if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ),
                sliver: SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (
                    context,
                    index,
                  ) {
                    return _buildParticipantCard(
                      list[index],
                    );
                  },
                ),
              ),
          ],
        ),
      )),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.fill,
        onPressed: _addParticipant,
        icon: const Icon(
          Icons.person_add_alt_1,
          color: AppTheme.onFill,
        ),
        label: const Text(
          'Inscrire',
          style: TextStyle(
            color: AppTheme.onFill,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // ===============================================================
  // HEADER
  // ===============================================================

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.frame,
            AppTheme.frame.withValues(
              alpha: 0.82,
            ),
          ],
        ),
        borderRadius: BorderRadius.circular(
          22,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.shadow,
            blurRadius: 18,
            offset: const Offset(
              0,
              6,
            ),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(
              12,
            ),
            decoration: BoxDecoration(
              color: AppTheme.onFill.withValues(
                alpha: 0.15,
              ),
              borderRadius: BorderRadius.circular(
                14,
              ),
            ),
            child: const Icon(
              Icons.school,
              color: AppTheme.onFill,
              size: 30,
            ),
          ),
          const SizedBox(
            width: 14,
          ),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Formations',
                  style: TextStyle(
                    color: AppTheme.onFill,
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(
                  height: 5,
                ),
                Text(
                  'Gérez les formations, les inscriptions '
                  'et les participants.',
                  style: TextStyle(
                    color: AppTheme.onFillMuted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // SELECTEUR FORMATION
  // ===============================================================

  Widget _buildFormationSelector() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(
          18,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.shadow,
            blurRadius: 10,
            offset: const Offset(
              0,
              3,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.school_outlined,
                color: AppTheme.primary,
              ),
              const SizedBox(
                width: 8,
              ),
              Expanded(
                child: Text(
                  'Mes formations',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Nouvelle formation',
                onPressed: _createFormation,
                icon: Icon(
                  Icons.add_circle,
                  color: AppTheme.accent,
                ),
              ),
            ],
          ),
          const SizedBox(
            height: 8,
          ),
          if (_loadingFormations)
            const LinearProgressIndicator()
          else if (_formations.isEmpty)
            Column(
              children: [
                Text(
                  'Aucune formation créée.',
                  style: TextStyle(
                    color: AppTheme.muted,
                  ),
                ),
                const SizedBox(
                  height: 10,
                ),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _createFormation,
                    icon: const Icon(
                      Icons.add,
                    ),
                    label: const Text(
                      'Créer une formation',
                    ),
                  ),
                ),
              ],
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _selectedFormationId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Formation active',
                prefixIcon: Icon(
                  Icons.school,
                ),
                border: OutlineInputBorder(),
              ),
              items: _formations.map(
                (formation) {
                  return DropdownMenuItem<String>(
                    value: formation['id'].toString(),
                    child: Text(
                      '${formation['name']} • ${formation['code']}'
                      '${_toDouble(formation['fee_amount']) > 0 ? ' • ${_formatMoney(_toDouble(formation['fee_amount']))} F' : ' • Gratuit'}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ).toList(),
              onChanged: (value) {
                if (value == null) {
                  return;
                }

                setState(() {
                  _selectedFormationId = value;
                });
              },
            ),
          if (_selectedFormationId != null && _formations.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _showFormationActions,
                icon: const Icon(
                  Icons.settings_outlined,
                  size: 18,
                ),
                label: const Text(
                  'Gérer la formation',
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===============================================================
  // ACTIONS FORMATION
  // ===============================================================

  Future<void> _showFormationActions() async {
    if (_selectedFormationId == null) {
      return;
    }

    Map<String, dynamic>? formation;

    for (final item in _formations) {
      if (item['id'].toString() == _selectedFormationId) {
        formation = item;
        break;
      }
    }

    if (formation == null) {
      return;
    }

    await showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(
              20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.school,
                  ),
                  title: Text(
                    formation!['name'].toString(),
                  ),
                  subtitle: Text(
                    'Code : ${formation['code']}',
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(
                    Icons.info_outline,
                  ),
                  title: const Text(
                    'Voir les informations',
                  ),
                  onTap: () {
                    Navigator.pop(
                      context,
                    );

                    _showFormationDetails(
                      formation!,
                    );
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: AppTheme.danger,
                  ),
                  title: Text(
                    'Désactiver la formation',
                    style: TextStyle(
                      color: AppTheme.danger,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(
                      context,
                    );

                    await _deleteFormation(
                      formation!,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ===============================================================
  // DETAILS FORMATION
  // ===============================================================

  Future<void> _showFormationDetails(
    Map<String, dynamic> formation,
  ) async {
    final db = await AppDatabase.instance.database;

    final count = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COUNT(*)
            FROM formation_participants
            WHERE formation_id = ?
              AND status = 'active'
            ''',
            [
              formation['id'].toString(),
            ],
          ),
        ) ??
        0;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            formation['name'].toString(),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoLine(
                'Code',
                formation['code'].toString(),
              ),
              _infoLine(
                'Formateur',
                formation['formateur_code'].toString(),
              ),
              _infoLine(
                'Participants',
                count.toString(),
              ),
              _infoLine(
                'Tarif',
                '${_formatMoney(_toDouble(formation['fee_amount']))} FCFA',
              ),
              _infoLine(
                'Description',
                (formation['description'] ?? 'Aucune description').toString(),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
              ),
              child: const Text(
                'Fermer',
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _infoLine(
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: 5,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              '$label :',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Text(value),
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // STATISTIQUES
  // ===============================================================

  Widget _buildStatistics() {
    return Row(
      children: [
        Expanded(
          child: _statBox(
            'Total',
            _total.toString(),
            Icons.people_outline,
            AppTheme.primary,
          ),
        ),
        const SizedBox(
          width: 8,
        ),
        Expanded(
          child: _statBox(
            'Attente',
            _waiting.toString(),
            Icons.hourglass_empty,
            AppTheme.warning,
          ),
        ),
        const SizedBox(
          width: 8,
        ),
        Expanded(
          child: _statBox(
            'Formation',
            _inTraining.toString(),
            Icons.school_outlined,
            AppTheme.accent,
          ),
        ),
        const SizedBox(
          width: 8,
        ),
        Expanded(
          child: _statBox(
            'Admis',
            _admitted.toString(),
            Icons.check_circle_outline,
            AppTheme.success,
          ),
        ),
      ],
    );
  }

  Widget _statBox(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: 12,
        horizontal: 5,
      ),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(
          15,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.shadow,
            blurRadius: 10,
            offset: const Offset(
              0,
              3,
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 19,
            color: color,
          ),
          const SizedBox(
            height: 4,
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: AppTheme.muted,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ===============================================================
  // RECHERCHE
  // ===============================================================

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Rechercher un participant...',
        prefixIcon: const Icon(
          Icons.search,
        ),
        suffixIcon: _searchController.text.isNotEmpty
            ? IconButton(
                onPressed: () {
                  _searchController.clear();
                },
                icon: const Icon(
                  Icons.clear,
                ),
              )
            : null,
        filled: true,
        fillColor: AppTheme.card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            16,
          ),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  // ===============================================================
  // ETAT VIDE
  // ===============================================================

  Widget _buildEmptyState() {
    final searching = _searchController.text.trim().isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(
          30,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              searching ? Icons.search_off : Icons.school_outlined,
              size: 60,
              color: AppTheme.muted,
            ),
            const SizedBox(
              height: 16,
            ),
            Text(
              searching ? 'Aucun participant trouvé' : 'Aucun participant',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(
              height: 8,
            ),
            Text(
              searching
                  ? 'Essayez avec un autre nom, téléphone ou formation.'
                  : 'Commencez par inscrire un participant à une formation.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.muted,
                fontSize: 13,
              ),
            ),
            if (!searching) ...[
              const SizedBox(
                height: 18,
              ),
              FilledButton.icon(
                onPressed: _addParticipant,
                icon: const Icon(
                  Icons.person_add,
                ),
                label: const Text(
                  'Inscrire un participant',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ===============================================================
  // UTILITAIRES
  // ===============================================================

  void _clearForm() {
    _nameController.clear();
    _phoneController.clear();
    _emailController.clear();

    _groupController.clear();

    _amountController.clear();
    _paidController.clear();

    _noteController.clear();

    _selectedStatus = 'EN_ATTENTE';

    _selectedFormationId =
        _formations.isNotEmpty ? _formations.first['id'].toString() : null;
  }

  double _parseAmount(
    String value,
  ) {
    final normalized = value
        .trim()
        .replaceAll(
          ' ',
          '',
        )
        .replaceAll(
          ',',
          '.',
        );

    return double.tryParse(
          normalized,
        ) ??
        0;
  }

  double _toDouble(
    dynamic value,
  ) {
    if (value == null) {
      return 0;
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value.toString(),
        ) ??
        0;
  }

  String _formatMoney(
    double amount,
  ) {
    final text = amount.round().toString();

    final buffer = StringBuffer();

    for (int i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) {
        buffer.write(' ');
      }

      buffer.write(
        text[i],
      );
    }

    return buffer.toString();
  }

  // ===============================================================
  // MESSAGES
  // ===============================================================

  void _showSuccess(
    String message,
  ) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.successFill,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showError(
    String message,
  ) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.dangerFill,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showFormError(
    BuildContext context,
    String message,
  ) {
    _showFormErrorWithMessenger(
      ScaffoldMessenger.of(context),
      message,
    );
  }

  void _showFormErrorWithMessenger(
    ScaffoldMessengerState messenger,
    String message,
  ) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.dangerFill,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
