import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/enums.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/page_body.dart';

/// Module 1 — sélection exclusive du profil au premier démarrage.
class CycleSelectionScreen extends StatelessWidget {
  const CycleSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: PageBody.narrow(
          child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Container(
                width: 128,
                height: 128,
                margin: const EdgeInsets.symmetric(horizontal: 48),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.card,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.shadow,
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/images/preco_pn_logo.jpeg',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'PRECO-POL',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Choisissez votre cycle de préparation.\n'
                'Ce choix adapte les questions et les examens.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.muted,
                ),
              ),
              const Spacer(),
              const _CycleButton(
                cycle: Cycle.officier,
                icon: Icons.shield_outlined,
              ),
              const SizedBox(height: 16),
              const _CycleButton(
                cycle: Cycle.commissaire,
                icon: Icons.star_outline,
              ),
              const Spacer(),
            ],
          ),
        ),
      )),
    );
  }
}

class _CycleButton extends StatelessWidget {
  final Cycle cycle;
  final IconData icon;

  const _CycleButton({
    required this.cycle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        icon: Icon(icon),
        label: Text(
          'Cycle ${cycle.label}',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        onPressed: () => _selectCycle(context),
      ),
    );
  }

  Future<void> _selectCycle(BuildContext context) async {
    await context.read<AppState>().selectCycle(cycle);
  }
}
