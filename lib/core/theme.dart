import 'package:flutter/material.dart';

/// Couleurs Owens Corning (OCF), identiques à la borne GAAN Secure.
class Ocf {
  Ocf._();

  static const Color ink = Color(0xFF001210);
  static const Color ink2 = Color(0xFF0B2420);
  static const Color lime = Color(0xFF82E635); // accents sur fond sombre uniquement
  static const Color green = Color(0xFF53B943);
  static const Color deepGreen = Color(0xFF2E9A48);
  static const Color mint = Color(0xFFEAF8E1);
  static const Color bg = Color(0xFFF5F7F4);
  static const Color surface = Colors.white;
  static const Color line = Color(0xFFE1E6E0);
  static const Color muted = Color(0xFF5E6E68);
  static const Color danger = Color(0xFFE0393E);
  static const Color dangerDark = Color(0xFFB3191E);
  static const Color warning = Color(0xFFF2A516);

  /// Un seul élément en dégradé de marque par écran (action principale).
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [lime, green, deepGreen],
  );

  static const LinearGradient darkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF06231C), ink],
  );

  /// Réservé au mode secours.
  static const LinearGradient emergencyGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF0565B), danger, dangerDark],
  );

  static List<BoxShadow> softShadow = [
    BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 24, offset: const Offset(0, 10)),
    BoxShadow(color: ink.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 1)),
  ];
}

ThemeData buildOcfTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Ocf.green,
      primary: Ocf.deepGreen,
      secondary: Ocf.lime,
      surface: Ocf.surface,
      error: Ocf.danger,
    ),
    scaffoldBackgroundColor: Ocf.bg,
    fontFamily: 'InterTight',
  );

  // Inter Tight embarquée (assets/fonts) : fonctionne hors ligne.
  final text = base.textTheme.apply(
    fontFamily: 'InterTight',
    bodyColor: Ocf.ink,
    displayColor: Ocf.ink,
  );

  final btnShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

  return base.copyWith(
    textTheme: text,
    appBarTheme: const AppBarTheme(
      backgroundColor: Ocf.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Ocf.ink,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Ocf.ink,
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: btnShape,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Ocf.ink,
        backgroundColor: Colors.white,
        minimumSize: const Size(44, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        side: const BorderSide(color: Ocf.line, width: 1.5),
        shape: btnShape,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Ocf.deepGreen,
        minimumSize: const Size(44, 44),
        shape: btnShape,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Ocf.line, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Ocf.line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Ocf.deepGreen, width: 2),
      ),
      labelStyle: const TextStyle(color: Ocf.muted),
      floatingLabelStyle: const TextStyle(color: Ocf.deepGreen, fontWeight: FontWeight.w600),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(side: BorderSide(color: Ocf.line)),
      selectedColor: Ocf.mint,
      backgroundColor: Colors.white,
      checkmarkColor: Ocf.deepGreen,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: Ocf.ink),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Ocf.deepGreen : Colors.white,
      ),
      side: const BorderSide(color: Ocf.muted, width: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: const DividerThemeData(color: Ocf.line, space: 1, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Ocf.ink,
    ),
    tabBarTheme: const TabBarTheme(
      labelColor: Ocf.deepGreen,
      unselectedLabelColor: Ocf.muted,
      indicatorColor: Ocf.deepGreen,
    ),
  );
}
