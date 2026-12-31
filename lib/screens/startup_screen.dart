import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/weave.dart';

/// Écran d'attente au lancement. Sur le web, il prolonge celui de
/// `web/index.html` : garder les mêmes couleurs, le même logo et les mêmes
/// textes aux deux endroits.
class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppTheme.frame,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: AppTheme.heroGradient,
            ),
          ),
          child: Column(
            children: [
              WeaveLoom.sample(height: 120),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.asset('assets/images/preco_pn_logo.jpeg',
                              width: 112, height: 112),
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'PRECO-POL',
                          style: TextStyle(
                            color: AppTheme.onFill,
                            fontSize: 30,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Votre concours de la Police nationale se prépare ici',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: AppTheme.frameIcon,
                              fontSize: 15,
                              height: 1.5),
                        ),
                        const SizedBox(height: 28),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: const SizedBox(
                            width: 180,
                            child: LinearProgressIndicator(
                              minHeight: 4,
                              color: AppTheme.frameAccent,
                              backgroundColor: AppTheme.onFillFaint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
