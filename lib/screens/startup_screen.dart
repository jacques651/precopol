import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/horizon.dart';

/// Écran d'attente au lancement. Sur le web, il prolonge celui de
/// `web/index.html` : garder les mêmes couleurs, le même disque et les
/// mêmes textes aux deux endroits.
class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: AppTheme.frame,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: AppTheme.sky,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                flex: 5,
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(
                          'PRECO-POL',
                          style: TextStyle(
                            color: AppTheme.onFill,
                            fontSize: 40,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -1,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Votre concours de la Police nationale '
                          'se prépare ici',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: AppTheme.frameIcon,
                              fontSize: 15,
                              height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Sunrise(radius: 110),
              LinearProgressIndicator(
                minHeight: 2,
                color: AppTheme.onFill,
                backgroundColor: AppTheme.frameAccent,
              ),
              Expanded(
                flex: 2,
                child:
                    ColoredBox(color: AppTheme.frame, child: SizedBox.expand()),
              ),
            ],
          ),
        ),
      );
}
