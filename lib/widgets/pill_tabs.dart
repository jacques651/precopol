import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Onglets en pilule : l'onglet actif est blanc sur un fond gris.
class PillTabs extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onSelected,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: AppTheme.surfaceAlt,
            borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, label) in labels.indexed)
              Flexible(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: Material(
                    color: i == index ? AppTheme.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () => onSelected(i),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        child: Center(
                          widthFactor: 1,
                          child: Text(label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 14,
                                  letterSpacing: 0,
                                  fontWeight: FontWeight.w600,
                                  color: i == index
                                      ? AppTheme.accent
                                      : AppTheme.muted)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
