// admin_home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/repositories/formateur_code_repository.dart';
import '../data/repositories/participant_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/trainer_application_repository.dart';
import '../data/repositories/user_repository.dart';
import '../models/formateur_code.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/offline_banner.dart';
import '../widgets/admin_header_bar.dart';
import '../widgets/admin_loading_skeleton.dart';
import '../widgets/pastel_tile.dart';
import 'learning_admin_screen.dart';
import 'premium_admin_screen.dart';
import 'trainer_applications_admin_screen.dart';

/// Espace Administrateur : gestion complète de la plateforme.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen>
    with SingleTickerProviderStateMixin {
  final FormateurCodeRepository _codeRepo = FormateurCodeRepository();
  final SettingsRepository _settings = SettingsRepository();
  final UserRepository _userRepo = UserRepository();
  final ParticipantRepository _participantRepo = ParticipantRepository();
  final TrainerApplicationRepository _trainerApplications =
      TrainerApplicationRepository();

  // ============================================================
  // DONNÉES
  // ============================================================

  List<FormateurCode> _codes = [];
  int _totalUsers = 0;
  int _totalParticipants = 0;
  int _pendingTrainerApplications = 0;

  bool _loading = true;
  bool _busy = false;

  String? _searchQuery;

  late final AnimationController _animationController;

  // Onglet sélectionné.
  int _selectedTab = 0;

  // ============================================================
  // FILTRAGE DES CODES
  // ============================================================

  List<FormateurCode> get _filteredCodes {
    if (_searchQuery == null || _searchQuery!.trim().isEmpty) {
      return _codes;
    }

    final String query = _searchQuery!.trim().toLowerCase();

    return _codes.where((FormateurCode code) {
      return code.code.toLowerCase().contains(query) ||
          (code.label?.toLowerCase().contains(query) ?? false) ||
          (code.usedBy?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  // ============================================================
  // STATISTIQUES
  // ============================================================

  int get _activeCount {
    return _codes.where((FormateurCode code) => code.active).length;
  }

  int get _usedCount {
    return _codes
        .where(
          (FormateurCode code) =>
              code.usedBy != null && code.usedBy!.isNotEmpty,
        )
        .length;
  }

  double get _usageRate {
    if (_codes.isEmpty) {
      return 0;
    }

    return _usedCount / _codes.length;
  }

  // ============================================================
  // INITIALISATION
  // ============================================================

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    // Différé après la 1re frame : évite un setState() pendant le build
    // (au moment où le routeur vient de basculer vers cet écran).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadAllData();
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  // ============================================================
  // CHARGEMENT DES DONNÉES
  // ============================================================

  Future<void> _loadAllData() async {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }

    try {
      // ----------------------------------------------------------
      // Charger les codes formateurs
      // ----------------------------------------------------------

      final List<FormateurCode> codes = await _codeRepo.all();

      codes.sort((FormateurCode a, FormateurCode b) {
        final String dateA = a.createdAt ?? '';
        final String dateB = b.createdAt ?? '';

        return dateB.compareTo(dateA);
      });

      // ----------------------------------------------------------
      // Charger les statistiques utilisateurs
      // ----------------------------------------------------------

      final user = await _userRepo.currentUser();
      final participants = await _participantRepo.all();
      final pendingTrainerApplications =
          await _trainerApplications.pendingCount();

      if (!mounted) {
        return;
      }

      setState(() {
        _codes = codes;
        _totalUsers = user != null ? 1 : 0;
        _totalParticipants = participants.length;
        _pendingTrainerApplications = pendingTrainerApplications;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
      });

      _showSnackbar(
        'Erreur de chargement : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void _showSnackbar(
    String message, {
    Color? color,
  }) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color ?? AppTheme.navy,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(12),
      ),
    );
  }

  // ============================================================
  // GÉNÉRATION D'UN CODE
  // ============================================================

  Future<void> _generateCode() async {
    final TextEditingController labelController = TextEditingController();

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.add_circle_outline,
                color: AppTheme.accent,
              ),
              SizedBox(width: 8),
              Text('Nouveau code formateur'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelController,
                decoration: InputDecoration(
                  labelText: 'Libellé (ex. Centre Ouaga)',
                  hintText: 'Facultatif',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(
                    Icons.label_outline,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              icon: const Icon(Icons.bolt_outlined),
              label: const Text('Générer'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        );
      },
    );

    if (ok != true) {
      labelController.dispose();
      return;
    }

    if (!mounted) {
      labelController.dispose();
      return;
    }

    setState(() {
      _busy = true;
    });

    try {
      final FormateurCode code = await _codeRepo.generate(
        label: labelController.text.trim(),
      );

      labelController.dispose();

      if (!mounted) {
        return;
      }

      setState(() {
        _busy = false;
      });

      await _loadAllData();

      if (!mounted) {
        return;
      }

      _showCodeDialog(code);
    } catch (e) {
      labelController.dispose();

      if (!mounted) {
        return;
      }

      setState(() {
        _busy = false;
      });

      _showSnackbar(
        'Erreur lors de la génération : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // AFFICHAGE DU CODE GÉNÉRÉ
  // ============================================================

  void _showCodeDialog(FormateurCode fc) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppTheme.accent,
                        AppTheme.accent.withValues(alpha: 0.7),
                      ],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle_outline,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Code généré avec succès !',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Transmettez ce code au formateur :',
                  style: TextStyle(
                    color: Colors.grey,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.navy.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.accent.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: SelectableText(
                    fc.code,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: AppTheme.navy,
                    ),
                  ),
                ),
                if (fc.label?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 8),
                  Text(
                    '📌 ${fc.label}',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: fc.code),
                          );

                          Navigator.pop(dialogContext);

                          _showSnackbar(
                            '✅ Code copié !',
                          );
                        },
                        icon: const Icon(
                          Icons.copy,
                          size: 18,
                        ),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        label: const Text('Copier'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);

                          Share.share(
                            '🔑 Ton code d\'accès Formateur — '
                            'PRECO-PN :\n\n'
                            '━━━━━━━━━━━━━━━━━━━━━━\n'
                            '  ${fc.code}\n'
                            '━━━━━━━━━━━━━━━━━━━━━━\n\n'
                            '📱 Télécharge l\'application : [lien]',
                          );
                        },
                        icon: const Icon(
                          Icons.share,
                          size: 18,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.accent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        label: const Text('Partager'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // SUPPRESSION D'UN CODE
  // ============================================================

  Future<void> _deleteCode(FormateurCode fc) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                Icons.delete_outline,
                color: Colors.red.shade400,
              ),
              const SizedBox(width: 8),
              const Text('Supprimer le code'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Voulez-vous supprimer le code "${fc.code}" ?',
              ),
              const SizedBox(height: 8),
              Text(
                '⚠️ Les formateurs déjà connectés avec ce code '
                'ne seront pas déconnectés.',
                style: TextStyle(
                  color: Colors.orange.shade700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade400,
              ),
              child: const Text('Supprimer'),
            ),
          ],
        );
      },
    );

    if (ok != true) {
      return;
    }

    try {
      await _codeRepo.delete(fc.code);

      if (!mounted) {
        return;
      }

      await _loadAllData();

      if (!mounted) {
        return;
      }

      _showSnackbar(
        '🗑️ Code supprimé',
        color: Colors.red.shade400,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showSnackbar(
        'Erreur lors de la suppression : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // ACTIVATION / DÉSACTIVATION
  // ============================================================

  Future<void> _toggleCode(FormateurCode fc) async {
    try {
      await _codeRepo.setActive(
        fc.code,
        !fc.active,
      );

      if (!mounted) {
        return;
      }

      await _loadAllData();

      if (!mounted) {
        return;
      }

      _showSnackbar(
        fc.active ? '🔒 Code désactivé' : '🔓 Code réactivé',
        color: fc.active ? Colors.orange : AppTheme.success,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showSnackbar(
        'Erreur : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // CODE ADMINISTRATEUR
  // ============================================================

  Future<void> _changeAdminCode() async {
    final String current = await _settings.adminCode();

    if (!mounted) {
      return;
    }

    final TextEditingController controller = TextEditingController(
      text: current,
    );

    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.security_outlined,
                color: AppTheme.navy,
              ),
              SizedBox(width: 8),
              Text('Code administrateur'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Modifiez le code d\'accès à l\'espace administrateur :',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                textCapitalization: TextCapitalization.characters,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'Nouveau code admin',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(
                    Icons.key,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );

    final String newCode = controller.text.trim();
    controller.dispose();

    if (ok != true || newCode.isEmpty) {
      return;
    }

    try {
      await _settings.setAdminCode(newCode);

      if (!mounted) {
        return;
      }

      _showSnackbar(
        '🔑 Code administrateur mis à jour !',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showSnackbar(
        'Erreur : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // EXPORT DES DONNÉES
  // ============================================================

  Future<void> _exportData() async {
    _showSnackbar(
      '📤 Export en cours...',
      color: AppTheme.accent,
    );

    try {
      await Future<void>.delayed(
        const Duration(seconds: 1),
      );

      final String summary = '''
PRECO-PN - Export des données
========================================
Date : ${DateTime.now()}

Codes formateurs :
- Total : ${_codes.length}
- Actifs : $_activeCount
- Utilisés : $_usedCount
- Taux d'utilisation : ${(_usageRate * 100).toStringAsFixed(0)} %

Utilisateurs :
- Total : $_totalUsers

Participants :
- Total : $_totalParticipants

Structure des concours :
- Concours professionnel
  • Officier
  • Commissaire

- Concours direct
  • Sous-officier
  • Officier
  • Commissaire
''';

      await Share.share(summary);

      if (!mounted) {
        return;
      }

      _showSnackbar(
        '✅ Export terminé !',
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      _showSnackbar(
        'Erreur export : $e',
        color: Colors.red,
      );
    }
  }

  // ============================================================
  // DÉCONNEXION
  // ============================================================

  Future<void> _logout() async {
    final appState = context.read<AppState>();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                Icons.logout,
                color: Colors.red.shade400,
              ),
              const SizedBox(width: 8),
              const Text('Quitter l\'espace'),
            ],
          ),
          content: const Text(
            'Vous allez revenir à l\'écran d\'accueil. '
            'Vos modifications sont sauvegardées.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade400,
              ),
              child: const Text('Quitter'),
            ),
          ],
        );
      },
    );

    if (ok == true && mounted) {
      // Laisse le dialogue se fermer avant de basculer l'écran racine.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      await appState.switchToCandidat();
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final List<FormateurCode> filtered = _filteredCodes;

    const List<String> tabs = [
      '📊 Tableau de bord',
      '🔑 Codes',
      '⚙️ Paramètres',
    ];

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AdminHeaderBar(
        pendingRequests: _pendingTrainerApplications,
        onOpenRequests: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const TrainerApplicationsAdminScreen(),
            ),
          );
          _loadAllData();
        },
        onRefresh: _loadAllData,
        onLogout: _logout,
      ),
      bottomNavigationBar: const OfflineBanner(),
      floatingActionButton:
          _selectedTab == 1 ? _buildFloatingActionButton() : null,
      body: _loading
          ? const AdminLoadingSkeleton()
          : Column(
              children: [
                // ------------------------------------------------
                // ONGLETS
                // ------------------------------------------------

                Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.shade100,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: List<Widget>.generate(
                      tabs.length,
                      (int index) {
                        final bool isSelected = _selectedTab == index;

                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedTab = index;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.navy
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                tabs[index],
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // ------------------------------------------------
                // CONTENU
                // ------------------------------------------------

                Expanded(
                  child: IndexedStack(
                    index: _selectedTab,
                    children: [
                      _buildDashboard(),
                      _buildCodesList(filtered),
                      _buildSettings(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ============================================================
  // TABLEAU DE BORD
  // ============================================================

  Widget _buildDashboard() {
    final int activeCount = _activeCount;
    final int usedCount = _usedCount;
    final double usageRate = _usageRate;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ------------------------------------------------------
          // CARTE DE BIENVENUE
          // ------------------------------------------------------

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: AppTheme.heroGradient,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.navy.withValues(alpha: 0.15),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Bonjour, Administrateur',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Gérez votre plateforme efficacement',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ------------------------------------------------------
          // VUE D'ENSEMBLE
          // ------------------------------------------------------

          const Text(
            '📊 Vue d\'ensemble',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),

          const SizedBox(height: 12),

          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.90,
            children: [
              _buildDashboardCard(
                icon: Icons.vpn_key,
                value: '${_codes.length}',
                label: 'Codes générés',
                color: AppTheme.navy,
              ),
              _buildDashboardCard(
                icon: Icons.check_circle,
                value: '$activeCount',
                label: 'Codes actifs',
                color: AppTheme.taupe,
              ),
              _buildDashboardCard(
                icon: Icons.people,
                value: '$_totalParticipants',
                label: 'Participants',
                color: AppTheme.coral,
              ),
              _buildDashboardCard(
                icon: Icons.percent,
                value: '${(usageRate * 100).toStringAsFixed(0)}%',
                label: 'Taux d\'utilisation',
                color: AppTheme.indigo,
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ------------------------------------------------------
          // STRUCTURE DES CONCOURS
          // ------------------------------------------------------

          _buildCompetitionStructure(),

          const SizedBox(height: 20),
          const Text('Pilotage métier',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const LearningAdminScreen())),
                    icon: const Icon(Icons.account_tree_outlined),
                    label: const Text('Programmes'))),
            const SizedBox(width: 12),
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PremiumAdminScreen())),
                    icon: const Icon(Icons.workspace_premium_outlined),
                    label: const Text('Premium'))),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TrainerApplicationsAdminScreen(),
                ),
              ),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Demandes formateur'),
            ),
          ),

          const SizedBox(height: 20),

          // ------------------------------------------------------
          // UTILISATION DES CODES
          // ------------------------------------------------------

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.shade100,
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Utilisation des codes',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '${(usageRate * 100).toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color:
                            usageRate > 0.5 ? AppTheme.success : Colors.orange,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: usageRate,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      usageRate > 0.7
                          ? AppTheme.success
                          : usageRate > 0.3
                              ? Colors.orange
                              : Colors.red.shade400,
                    ),
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$usedCount utilisés sur ${_codes.length}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      '${_codes.length - usedCount} disponibles',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STRUCTURE DES CONCOURS
  // ============================================================

  Widget _buildCompetitionStructure() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade100,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.account_tree_outlined,
                color: AppTheme.navy,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Structure des concours',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Concours professionnel.
          _buildCompetitionType(
            icon: Icons.work_outline,
            title: 'Concours professionnel',
            color: AppTheme.indigo,
            cycles: const [
              'Officier',
              'Commissaire',
            ],
          ),

          const SizedBox(height: 10),

          // Concours direct.
          _buildCompetitionType(
            icon: Icons.school_outlined,
            title: 'Concours direct',
            color: AppTheme.coral,
            cycles: const [
              'Sous-officier',
              'Officier',
              'Commissaire',
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompetitionType({
    required IconData icon,
    required String title,
    required Color color,
    required List<String> cycles,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.15),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: cycles.map((String cycle) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: color.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Text(
                        cycle,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // CARTE STATISTIQUE
  // ============================================================

  Widget _buildDashboardCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return PastelTile(
      icon: icon,
      title: value,
      subtitle: label,
      color: color,
      titleFontSize: 20,
      subtitleFontSize: 11,
      iconBubbleSize: 62,
      iconSize: 26,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 18,
      ),
    );
  }

  // ============================================================
  // LISTE DES CODES
  // ============================================================

  Widget _buildCodesList(
    List<FormateurCode> filtered,
  ) {
    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: filtered.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    100,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (
                    BuildContext context,
                    int index,
                  ) {
                    return _buildCodeCard(
                      filtered[index],
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ============================================================
  // BARRE DE RECHERCHE
  // ============================================================

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 8,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.shade100,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: TextField(
          onChanged: (String value) {
            setState(() {
              _searchQuery = value;
            });
          },
          decoration: InputDecoration(
            hintText: 'Rechercher un code, centre ou formateur...',
            prefixIcon: const Icon(
              Icons.search,
              color: Colors.grey,
            ),
            suffixIcon: _searchQuery != null && _searchQuery!.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.clear,
                      color: Colors.grey,
                    ),
                    onPressed: () {
                      setState(() {
                        _searchQuery = null;
                      });
                    },
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 10,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CARTE D'UN CODE
  // ============================================================

  Widget _buildCodeCard(FormateurCode fc) {
    final bool isActive = fc.active;
    final bool isUsed = fc.usedBy != null && fc.usedBy!.isNotEmpty;
    final bool hasLabel = fc.label != null && fc.label!.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isActive
              ? AppTheme.success.withValues(
                  alpha: 0.3,
                )
              : Colors.grey.withValues(
                  alpha: 0.2,
                ),
          width: 1,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isActive ? Colors.white : Colors.grey.shade50,
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isActive
                  ? AppTheme.success.withValues(
                      alpha: 0.15,
                    )
                  : Colors.grey.withValues(
                      alpha: 0.15,
                    ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isActive ? Icons.vpn_key : Icons.key_off,
              color: isActive ? AppTheme.success : Colors.grey,
              size: 20,
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  fc.code,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    letterSpacing: 1,
                    color: isActive ? AppTheme.navy : Colors.grey,
                  ),
                ),
              ),
              _buildStatusChip(
                isActive,
                isUsed,
              ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              if (hasLabel)
                Text(
                  '📌 ${fc.label}',
                  style: const TextStyle(
                    fontSize: 12,
                  ),
                ),
              if (isUsed)
                Text(
                  '👤 Utilisé par ${fc.usedBy}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
              Text(
                '🕐 ${_formatDate(
                  DateTime.tryParse(
                        fc.createdAt ?? '',
                      ) ??
                      DateTime(
                        2020,
                        1,
                        1,
                      ),
                )}',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey.shade500,
                ),
              ),
            ],
          ),
          trailing: PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              color: isActive ? AppTheme.navy : Colors.grey,
              size: 20,
            ),
            onSelected: (String value) {
              switch (value) {
                case 'copy':
                  Clipboard.setData(
                    ClipboardData(
                      text: fc.code,
                    ),
                  );

                  _showSnackbar(
                    '📋 Code copié !',
                  );
                  break;

                case 'share':
                  Share.share(
                    '🔑 Code Formateur — '
                    'PRECO-PN :\n'
                    '━━━━━━━━━━━━━━━━━━━━━━\n'
                    '  ${fc.code}\n'
                    '━━━━━━━━━━━━━━━━━━━━━━\n'
                    '📌 ${fc.label ?? "Code d'accès"}',
                  );
                  break;

                case 'toggle':
                  _toggleCode(fc);
                  break;

                case 'delete':
                  _deleteCode(fc);
                  break;
              }
            },
            itemBuilder: (BuildContext context) => [
              const PopupMenuItem<String>(
                value: 'copy',
                child: Row(
                  children: [
                    Icon(
                      Icons.copy,
                      size: 16,
                    ),
                    SizedBox(width: 8),
                    Text('Copier'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'share',
                child: Row(
                  children: [
                    Icon(
                      Icons.share,
                      size: 16,
                    ),
                    SizedBox(width: 8),
                    Text('Partager'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'toggle',
                child: Row(
                  children: [
                    Icon(
                      isActive ? Icons.lock_outline : Icons.lock_open_outlined,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isActive ? 'Désactiver' : 'Réactiver',
                    ),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: Colors.red,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Supprimer',
                      style: TextStyle(
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          onTap: () {
            _showCodeDetails(fc);
          },
        ),
      ),
    );
  }

  // ============================================================
  // STATUT DU CODE
  // ============================================================

  Widget _buildStatusChip(
    bool isActive,
    bool isUsed,
  ) {
    String label;
    Color color;
    Color bgColor;

    if (!isActive) {
      label = 'Désactivé';
      color = Colors.grey;
      bgColor = Colors.grey.shade200;
    } else if (isUsed) {
      label = '✓ Utilisé';
      color = AppTheme.success;
      bgColor = AppTheme.success.withValues(alpha: 0.15);
    } else {
      label = 'Disponible';
      color = Colors.orange;
      bgColor = Colors.orange.withValues(alpha: 0.15);
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  // ============================================================
  // DÉTAILS D'UN CODE
  // ============================================================

  void _showCodeDetails(FormateurCode fc) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      builder: (BuildContext bottomSheetContext) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.navy.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.info_outline,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Détails du code',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.navy,
                          ),
                        ),
                        Text(
                          fc.code,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              _buildDetailRow(
                'Statut',
                fc.active ? '✅ Actif' : '❌ Désactivé',
              ),
              if (fc.label != null && fc.label!.isNotEmpty)
                _buildDetailRow(
                  'Libellé',
                  fc.label!,
                ),
              if (fc.usedBy != null && fc.usedBy!.isNotEmpty)
                _buildDetailRow(
                  'Utilisé par',
                  fc.usedBy!,
                ),
              _buildDetailRow(
                'Créé le',
                _formatDate(
                  DateTime.tryParse(
                        fc.createdAt ?? '',
                      ) ??
                      DateTime(
                        2020,
                        1,
                        1,
                      ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(
                      bottomSheetContext,
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.navy,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        12,
                      ),
                    ),
                  ),
                  child: const Text('Fermer'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ============================================================
  // LIGNE DE DÉTAIL
  // ============================================================

  Widget _buildDetailRow(
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PARAMÈTRES
  // ============================================================

  Widget _buildSettings() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '⚙️ Paramètres',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 16),

          // ------------------------------------------------------
          // SÉCURITÉ
          // ------------------------------------------------------

          _buildSettingsCard(
            title: '🔒 Sécurité',
            icon: Icons.security_outlined,
            items: [
              SettingsItem(
                title: 'Code administrateur',
                subtitle: 'Modifier le code d\'accès admin',
                icon: Icons.key,
                onTap: _changeAdminCode,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ------------------------------------------------------
          // DONNÉES
          // ------------------------------------------------------

          _buildSettingsCard(
            title: '📊 Données',
            icon: Icons.data_usage_outlined,
            items: [
              SettingsItem(
                title: 'Exporter les données',
                subtitle: 'Générer un rapport complet',
                icon: Icons.upload_file,
                onTap: _exportData,
              ),
              SettingsItem(
                title: 'Actualiser les données',
                subtitle: 'Recharger toutes les données',
                icon: Icons.refresh,
                onTap: _loadAllData,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ------------------------------------------------------
          // CONCOURS
          // ------------------------------------------------------

          _buildSettingsCard(
            title: '🎓 Concours',
            icon: Icons.school_outlined,
            items: [
              const SettingsItem(
                title: 'Concours professionnel',
                subtitle: 'Officier • Commissaire',
                icon: Icons.work_outline,
                onTap: null,
              ),
              const SettingsItem(
                title: 'Concours direct',
                subtitle: 'Sous-officier • Officier • Commissaire',
                icon: Icons.school_outlined,
                onTap: null,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // ------------------------------------------------------
          // INFORMATION
          // ------------------------------------------------------

          _buildSettingsCard(
            title: 'ℹ️ Information',
            icon: Icons.info_outline,
            items: [
              const SettingsItem(
                title: 'Version',
                subtitle: 'PRECO-PN v1.0.0',
                icon: Icons.apps,
                onTap: null,
              ),
              SettingsItem(
                title: 'À propos',
                subtitle: 'Application de préparation aux concours',
                icon: Icons.info_outline,
                onTap: _showAboutDialog,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ------------------------------------------------------
          // QUITTER
          // ------------------------------------------------------

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _logout,
              icon: const Icon(
                Icons.logout,
                color: Colors.red,
              ),
              label: const Text(
                'Quitter l\'espace administrateur',
                style: TextStyle(
                  color: Colors.red,
                ),
              ),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: BorderSide(
                  color: Colors.red.shade200,
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // CARTE DES PARAMÈTRES
  // ============================================================

  Widget _buildSettingsCard({
    required String title,
    required IconData icon,
    required List<SettingsItem> items,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade100,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: AppTheme.navy,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navy,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...items.map(
            (SettingsItem item) {
              // Material : support requis pour l'effet au toucher du ListTile.
              return Material(
                type: MaterialType.transparency,
                child: ListTile(
                  leading: Icon(
                    item.icon,
                    color: AppTheme.navy,
                    size: 20,
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: item.subtitle != null
                      ? Text(
                          item.subtitle!,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        )
                      : null,
                  trailing: item.onTap != null
                      ? const Icon(
                          Icons.chevron_right,
                          color: Colors.grey,
                        )
                      : null,
                  onTap: item.onTap,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ============================================================
  // À PROPOS
  // ============================================================

  void _showAboutDialog() {
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text('À propos'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PRECO-PN',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text('Version 1.0.0'),
              SizedBox(height: 8),
              Text(
                'Application de préparation aux concours '
                'de la Police Nationale du Burkina Faso.',
                style: TextStyle(height: 1.5),
              ),
              SizedBox(height: 12),
              Text(
                'Structure des concours :\n'
                '• Concours professionnel\n'
                '  - Officier\n'
                '  - Commissaire\n\n'
                '• Concours direct\n'
                '  - Sous-officier\n'
                '  - Officier\n'
                '  - Commissaire\n\n'
                'Fonctionnalités :\n'
                '• QCM et concours blancs\n'
                '• Assistant IA\n'
                '• Espace formateur\n'
                '• Gestion administrative',
                style: TextStyle(height: 1.5),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.navy,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // ÉTAT VIDE
  // ============================================================

  Widget _buildEmptyState() {
    final bool isSearching = _searchQuery != null && _searchQuery!.isNotEmpty;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.navy.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.vpn_key_off,
              size: 60,
              color: Colors.grey.shade400,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isSearching ? 'Aucun résultat trouvé' : 'Aucun code généré',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isSearching
                ? 'Essayez une autre recherche'
                : 'Appuyez sur le bouton + pour générer un code',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
          ),
          if (!isSearching) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _generateCode,
              icon: const Icon(Icons.add),
              label: const Text(
                'Générer un code',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // FLOATING ACTION BUTTON
  // ============================================================

  Widget _buildFloatingActionButton() {
    return FloatingActionButton.extended(
      onPressed: _busy ? null : _generateCode,
      backgroundColor: AppTheme.accent,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(
              Icons.add,
              color: Colors.white,
            ),
      label: const Text(
        'Générer un code',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(30),
      ),
    );
  }

  // ============================================================
  // FORMATAGE DE DATE
  // ============================================================

  String _formatDate(DateTime date) {
    final DateTime now = DateTime.now();
    final Duration diff = now.difference(date);

    if (diff.isNegative) {
      return 'À l\'instant';
    }

    if (diff.inDays > 0) {
      return '${diff.inDays}j';
    }

    if (diff.inHours > 0) {
      return '${diff.inHours}h';
    }

    if (diff.inMinutes > 0) {
      return '${diff.inMinutes}min';
    }

    return 'À l\'instant';
  }
}

// ============================================================
// CLASSE D'AIDE POUR LES PARAMÈTRES
// ============================================================

class SettingsItem {
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;

  const SettingsItem({
    required this.title,
    this.subtitle,
    required this.icon,
    this.onTap,
  });
}
