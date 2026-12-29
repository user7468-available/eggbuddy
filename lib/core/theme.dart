import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Brand palette: a warm "egg" theme (yolk + shell) with friendly accents.
/// Every feature gets its own accent colour so elderly users can recognise
/// sections by colour as well as by icon and label.
class EggColors {
  static const yolk = Color(0xFFFFB300);
  static const yolkDeep = Color(0xFFF08A00);
  static const shell = Color(0xFFFFF8EC);
  static const coral = Color(0xFFFF7A59);
  static const teal = Color(0xFF13A3A3);
  static const lavender = Color(0xFF8E7CF0);
  static const leaf = Color(0xFF43A047);
  static const sky = Color(0xFF3B8BEB);
  static const rose = Color(0xFFE85D8A);

  /// Section accents.
  static const robot = sky;
  static const vision = lavender;
  static const log = teal;
  static const activities = coral;
  static const home = yolkDeep;
  static const visits = rose;
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    // Simple, modern palette: neutral off-white (light) or true black
    // ("black" theme) surfaces, with the yolk colour as the only strong accent.
    final seeded = ColorScheme.fromSeed(
      seedColor: EggColors.yolk,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      contrastLevel: 0.3,
    );
    final scheme = isDark
        ? seeded.copyWith(
            primary: EggColors.yolk,
            onPrimary: const Color(0xFF2A1C00),
            primaryContainer: const Color(0xFF3D2C00),
            onPrimaryContainer: const Color(0xFFFFE3A3),
            surface: const Color(0xFF000000),
            onSurface: const Color(0xFFF5F5F5),
            onSurfaceVariant: const Color(0xFFB3B3B3),
            surfaceContainerLowest: const Color(0xFF000000),
            surfaceContainerLow: const Color(0xFF0F0F0F),
            surfaceContainer: const Color(0xFF151515),
            surfaceContainerHigh: const Color(0xFF1C1C1C),
            surfaceContainerHighest: const Color(0xFF242424),
            outline: const Color(0xFF5C5C5C),
            outlineVariant: const Color(0xFF2A2A2A),
          )
        : seeded.copyWith(
            // Bold text on it is "large text", so 3:1+ contrast is enough.
            primary: const Color(0xFFD97706),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFFE8B8),
            onPrimaryContainer: const Color(0xFF3A2600),
            surface: const Color(0xFFFAFAF8),
            onSurface: const Color(0xFF16140F),
            onSurfaceVariant: const Color(0xFF5E5A52),
            surfaceContainerLowest: const Color(0xFFFFFFFF),
            surfaceContainerLow: const Color(0xFFFFFFFF),
            surfaceContainer: const Color(0xFFF3F2EF),
            surfaceContainerHigh: const Color(0xFFEDECE8),
            surfaceContainerHighest: const Color(0xFFE6E4DF),
            outline: const Color(0xFF8A857B),
            outlineVariant: const Color(0xFFE4E1DA),
          );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
    );
    final t = base.textTheme;
    final radius = BorderRadius.circular(18);

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: t.copyWith(
        displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800),
        headlineMedium: t.headlineMedium
            ?.copyWith(fontSize: 30, fontWeight: FontWeight.w800),
        headlineSmall: t.headlineSmall
            ?.copyWith(fontSize: 26, fontWeight: FontWeight.w700),
        titleLarge:
            t.titleLarge?.copyWith(fontSize: 24, fontWeight: FontWeight.w700),
        titleMedium:
            t.titleMedium?.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
        bodyLarge: t.bodyLarge?.copyWith(fontSize: 20, height: 1.4),
        bodyMedium: t.bodyMedium?.copyWith(fontSize: 18, height: 1.4),
        bodySmall: t.bodySmall?.copyWith(fontSize: 16),
        labelLarge:
            t.labelLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        // Dark status-bar icons on the light cream background (and vice versa).
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: t.headlineSmall?.copyWith(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
          textStyle:
              const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 64),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          textStyle:
              const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          side: BorderSide(color: scheme.outline, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 56),
          textStyle:
              const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        labelStyle: const TextStyle(fontSize: 20),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 2.5),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
      navigationBarTheme: NavigationBarThemeData(
        height: 84,
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 30)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        contentTextStyle: const TextStyle(fontSize: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
