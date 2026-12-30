import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tuile pastel centrée inspirée d'un tableau de bord mobile moderne.
class PastelTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;
  final double titleFontSize;
  final double subtitleFontSize;
  final double iconBubbleSize;
  final double iconSize;
  final EdgeInsetsGeometry padding;
  final int titleMaxLines;
  final int subtitleMaxLines;

  const PastelTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
    this.titleFontSize = 16,
    this.subtitleFontSize = 12,
    this.iconBubbleSize = 72,
    this.iconSize = 30,
    this.padding = const EdgeInsets.all(20),
    this.titleMaxLines = 2,
    this.subtitleMaxLines = 3,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Ink(
          padding: padding,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: color.withValues(alpha: 0.18),
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 205;
              final bubbleSize = compact
                  ? math.min(iconBubbleSize, 58).toDouble()
                  : iconBubbleSize;
              final effectiveIconSize = compact
                  ? math.min(iconSize, bubbleSize * 0.42).toDouble()
                  : iconSize;
              final effectiveTitleSize =
                  compact
                      ? math.max(13, titleFontSize - 1).toDouble()
                      : titleFontSize;
              final effectiveSubtitleSize = compact
                  ? math.max(10, subtitleFontSize - 1).toDouble()
                  : subtitleFontSize;
              final titleSpacing = compact ? 10.0 : 18.0;
              final subtitleSpacing = compact ? 4.0 : 8.0;
              final lines = compact
                  ? math.min(subtitleMaxLines, 2)
                  : subtitleMaxLines;

              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: bubbleSize,
                    height: bubbleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          color,
                          color.withValues(alpha: 0.80),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.28),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(
                      icon,
                      color: Colors.white,
                      size: effectiveIconSize,
                    ),
                  ),
                  SizedBox(height: titleSpacing),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: effectiveTitleSize,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                      height: 1.25,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: titleMaxLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: subtitleSpacing),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: effectiveSubtitleSize,
                      color: AppTheme.ink.withValues(alpha: 0.74),
                      height: 1.35,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: lines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
