import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:police_concours_bf/theme/app_theme.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  tearDown(() => AppTheme.isDark = false);

  for (final dark in [false, true]) {
    test('textes lisibles en mode ${dark ? 'sombre' : 'clair'}', () {
      AppTheme.isDark = dark;
      final surfaces = {
        'fond': AppTheme.surface,
        'carte': AppTheme.card,
        'fond secondaire': AppTheme.surfaceAlt,
        'teinte': AppTheme.tint,
      };
      final texts = {
        'texte': AppTheme.ink,
        'texte secondaire': AppTheme.muted,
        'principal': AppTheme.primary,
        'accent': AppTheme.accent,
        'succès': AppTheme.success,
        'erreur': AppTheme.danger,
        'alerte': AppTheme.warning,
        'info': AppTheme.info,
        'violet': AppTheme.violet,
        'rose': AppTheme.pink,
      };
      surfaces.forEach((surfaceName, surface) {
        texts.forEach((textName, text) {
          expect(contrast(text, surface), greaterThanOrEqualTo(4.5),
              reason: '$textName sur $surfaceName');
          // Badges : texte sur un fond teinté de sa propre couleur.
          final badge = Color.alphaBlend(
              // L'accent n'est utilisé qu'en teinte légère.
              text.withValues(alpha: textName == 'accent' ? 0.12 : 0.15),
              AppTheme.card);
          expect(contrast(text, badge), greaterThanOrEqualTo(4.5),
              reason: 'badge $textName');
        });
      });
      expect(contrast(AppTheme.fieldBorder, AppTheme.card),
          greaterThanOrEqualTo(3),
          reason: 'bordure des champs');
    });
  }

  test('textes lisibles sur le cadre et les fonds pleins', () {
    for (final background in [
      ...AppTheme.sky,
      AppTheme.frame,
      AppTheme.frameEnd,
      AppTheme.fill,
      AppTheme.successFill,
      AppTheme.dangerFill,
      AppTheme.warningFill,
    ]) {
      expect(contrast(AppTheme.onFill, background), greaterThanOrEqualTo(4.5));
    }
    for (final text in [
      AppTheme.frameAccent,
      AppTheme.frameIcon,
      AppTheme.frameText,
      AppTheme.frameWarning,
    ]) {
      expect(contrast(text, AppTheme.frameEnd), greaterThanOrEqualTo(4.5));
    }
  });
}
