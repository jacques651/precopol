import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Limite la largeur du contenu et le centre sur les grands écrans.
/// Sur téléphone, le contenu occupe toute la largeur.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.maxWidth = 1120});

  /// Formulaires, questions et textes à lire.
  const PageBody.narrow({super.key, required this.child}) : maxWidth = 760;

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topCenter,
          heightFactor: constraints.hasBoundedHeight ? null : 1,
          child: SizedBox(
            width: math.min(constraints.maxWidth, maxWidth),
            height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
            child: child,
          ),
        ),
      );
}

/// Barre d'action du bas, alignée sur [PageBody.narrow].
class PageActionBar extends StatelessWidget {
  const PageActionBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      );
}
