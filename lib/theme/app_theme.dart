import 'package:flutter/material.dart';

/// Thème Vert-Ardoise de PRECO-POL, en mode clair et en mode sombre.
///
/// Trois familles de couleurs :
/// - le CADRE (menu, bannières, en-têtes) : identique dans les deux modes ;
/// - les FONDS PLEINS (`...Fill`) : toujours lisibles avec un texte [onFill] ;
/// - les couleurs de CONTENU : elles changent selon le mode, et chaque couleur
///   de texte garde un contraste d'au moins 4,5:1 sur les surfaces du mode.
///
/// Les contrastes sont contrôlés par `test/app_theme_contrast_test.dart`.
class AppTheme {
  AppTheme._();

  /// Mode actif. Modifié uniquement par `ThemeController`.
  static bool isDark = false;

  static Color _pick(int light, int dark) => Color(isDark ? dark : light);

  // Cadre, identique dans les deux modes.
  static const Color frame = Color(0xFF0F2F2C);
  static const Color frameEnd = Color(0xFF134E4A);
  static const Color frameAccent = Color(0xFF6EE7C8);
  static const Color frameIcon = Color(0xFF9EE6D3);
  static const Color frameText = Color(0xFFD5E5E1);
  static const Color frameWarning = Color(0xFFFCD34D);
  static const List<Color> heroGradient = <Color>[frame, frameEnd];

  // Fonds pleins, à utiliser avec un texte [onFill].
  static const Color fill = Color(0xFF0F766E);
  static const Color fillEnd = Color(0xFF134E4A);
  static const Color successFill = Color(0xFF15803D);
  static const Color dangerFill = Color(0xFFB91C1C);
  static const Color warningFill = Color(0xFFB45309);
  static const Color onFill = Color(0xFFFFFFFF);
  static const Color onFillMuted = Color(0xD9FFFFFF);
  static const Color onFillFaint = Color(0x4DFFFFFF);

  // Fils et bois du métier à tisser, identiques dans les deux modes.
  static const Color clothCotton = Color(0xFFF3EFE2);
  static const Color clothIndigo = Color(0xFF26337A);
  static const Color clothOchre = Color(0xFFD18A0B);
  static const Color clothBrick = Color(0xFFA93A26);
  static const Color clothBrown = Color(0xFF2A1A10);
  static const Color clothShade = Color(0x29000000);
  static const Color loomWood = Color(0xFF7A4A22);
  static const Color loomWoodLight = Color(0xFFA86A35);
  static const Color frameThread = Color(0x8CCFE5DF);

  // Liseré et focus.
  static const Color focus = Color(0xFF14B8A6);

  // Surfaces.
  static Color get surface => _pick(0xFFF2F6F5, 0xFF0A1413);
  static Color get card => _pick(0xFFFFFFFF, 0xFF12211F);
  static Color get surfaceAlt => _pick(0xFFE8EFED, 0xFF1C302D);
  static Color get tint => _pick(0xFFF0FDFA, 0xFF14332F);
  static Color get border => _pick(0xFFE3EBE8, 0xFF2A423E);
  static Color get fieldBorder => _pick(0xFF7C8F8B, 0xFF6B8580);
  static Color get shadow => _pick(0x0F0F2F2C, 0x59000000);

  // Fils pas encore tissés, dans les pages.
  static Color get warp => _pick(0xFFE4EBE8, 0xFF1B2C2A);
  static Color get warpThread => _pick(0xFFB4C5BF, 0xFF4A645F);

  /// Police des titres. Une seule ligne à changer pour toute l'application.
  static const String displayFont = 'Inter';

  /// Titre marqué. Sans [color], il suit le mode clair ou sombre.
  static TextStyle display(double size, {Color? color}) => TextStyle(
        fontFamily: displayFont,
        fontSize: size,
        height: 1.12,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
        color: color ?? ink,
      );

  /// Coins droits, comme une bande de tissu.
  static const double radius = 6;

  // Textes et icônes.
  static Color get ink => _pick(0xFF0F172A, 0xFFF1F5F4);
  static Color get muted => _pick(0xFF475569, 0xFFA9BBB7);
  static Color get primary => _pick(0xFF134E4A, 0xFF9EE6D3);
  static Color get accent => _pick(0xFF0F766E, 0xFF2DD4BF);
  static Color get success => _pick(0xFF166534, 0xFF4ADE80);
  static Color get danger => _pick(0xFFB91C1C, 0xFFFCA5A5);
  static Color get warning => _pick(0xFF92400E, 0xFFFBBF24);
  static Color get info => _pick(0xFF1D4ED8, 0xFF93C5FD);
  static Color get violet => _pick(0xFF6D28D9, 0xFFC4B5FD);
  static Color get pink => _pick(0xFFBE185D, 0xFFF9A8D4);

  /// Dégradé du bouton principal.
  static Widget _gradientBackground(
      BuildContext context, Set<WidgetState> states, Widget? child) {
    if (states.contains(WidgetState.disabled)) return child!;
    return Ink(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(colors: [fill, fillEnd]),
      ),
      child: child,
    );
  }

  /// Pour un bouton qui garde sa propre couleur, par exemple « Supprimer ».
  static Widget plainBackground(
          BuildContext context, Set<WidgetState> states, Widget? child) =>
      child!;

  static ThemeData get theme {
    final scheme = ColorScheme.fromSeed(
      seedColor: fill,
      brightness: isDark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: accent,
      onPrimary: isDark ? frame : onFill,
      secondary: accent,
      onSecondary: isDark ? frame : onFill,
      secondaryContainer: tint,
      onSecondaryContainer: primary,
      tertiary: success,
      error: danger,
      onError: isDark ? frame : onFill,
      surface: card,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerHighest: surfaceAlt,
      outline: fieldBorder,
      outlineVariant: border,
    );

    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      canvasColor: card,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: frame,
        foregroundColor: onFill,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: displayFont,
          color: onFill,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
        iconTheme: IconThemeData(color: frameIcon),
        actionsIconTheme: IconThemeData(color: frameIcon),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: border),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, space: 1, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        modalBackgroundColor: card,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 720),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: frameEnd,
        contentTextStyle: const TextStyle(
          fontFamily: 'Inter',
          color: onFill,
          fontWeight: FontWeight.w600,
        ),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
      listTileTheme: ListTileThemeData(iconColor: muted, textColor: ink),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        labelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: field(fieldBorder),
        enabledBorder: field(fieldBorder),
        focusedBorder: field(focus, 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: fill,
          backgroundBuilder: _gradientBackground,
          foregroundColor: onFill,
          disabledBackgroundColor: surfaceAlt,
          disabledForegroundColor: muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
          textStyle: const TextStyle(
              fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: card,
          foregroundColor: accent,
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: accent),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: fill,
        foregroundColor: onFill,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: tint,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? accent : muted)),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontFamily: 'Inter',
              fontSize: 11,
              letterSpacing: 0,
              fontWeight: FontWeight.w600,
              color: states.contains(WidgetState.selected) ? accent : muted,
            )),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: muted,
        indicatorColor: accent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceAlt,
        selectedColor: tint,
        disabledColor: surfaceAlt,
        checkmarkColor: accent,
        labelStyle: TextStyle(
            fontFamily: 'Inter', color: ink, fontWeight: FontWeight.w600),
        secondaryLabelStyle: TextStyle(
            fontFamily: 'Inter', color: primary, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: focus.withValues(alpha: 0.30),
        selectionHandleColor: accent,
      ),
    );
  }
}
