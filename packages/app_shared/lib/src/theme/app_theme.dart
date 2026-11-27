import 'package:material_ui/material_ui.dart';

import 'astryx_tokens.dart';

/// Builds Flutter [ThemeData] from the Astryx token set.
///
/// [touch] selects Astryx's coarse-pointer type ramp, so the same screen reads
/// correctly on a phone instead of shipping desktop-sized text.
abstract final class AppTheme {
  static ThemeData light({bool touch = false}) =>
      _build(Brightness.light, touch);

  static ThemeData dark({bool touch = false}) => _build(Brightness.dark, touch);

  static ThemeData _build(Brightness brightness, bool touch) {
    final AstryxColors colors = brightness == Brightness.dark
        ? Astryx.dark
        : Astryx.light;
    final AstryxType type = touch ? AstryxType.touch : AstryxType.desktop;
    final bool isDark = brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      // Astryx stays flat; skipping the M3 ink sparkle also avoids the extra
      // shader asset entirely.
      splashFactory: InkRipple.splashFactory,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: colors.accent,
        onPrimary: colors.onAccent,
        secondary: colors.info,
        onSecondary: isDark ? const Color(0xFF111111) : Colors.white,
        error: colors.error,
        onError: isDark ? const Color(0xFF111111) : Colors.white,
        surface: colors.backgroundSurface,
        onSurface: colors.textPrimary,
        surfaceContainerHighest: colors.backgroundMuted,
        outline: colors.borderEmphasized,
        outlineVariant: colors.border,
      ),
      scaffoldBackgroundColor: colors.backgroundBody,
      canvasColor: colors.backgroundSurface,
      dividerTheme: DividerThemeData(color: colors.border, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.backgroundSurface,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: Astryx.fontFamily,
          fontSize: type.base,
          fontWeight: FontWeight.w600,
          color: colors.textPrimary,
        ),
      ),
      textTheme: _textTheme(type, colors),
    );
  }

  /// Maps Astryx's named text roles onto Material's slots.
  static TextTheme _textTheme(AstryxType t, AstryxColors c) {
    TextStyle style(double size, FontWeight weight, double height) => TextStyle(
      fontFamily: Astryx.fontFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      color: c.textPrimary,
    );

    return TextTheme(
      displayLarge: style(t.xl5, FontWeight.w400, 1.24),
      displayMedium: style(t.xl4, FontWeight.w400, 1.26),
      displaySmall: style(t.xl3, FontWeight.w400, 1.38),
      headlineLarge: style(t.xl2, FontWeight.w600, 1.33),
      headlineMedium: style(t.xl, FontWeight.w600, 1.4),
      headlineSmall: style(t.lg, FontWeight.w700, 1.41),
      titleLarge: style(t.base, FontWeight.w700, 1.43),
      titleMedium: style(t.sm, FontWeight.w600, 1.67),
      titleSmall: style(t.xs, FontWeight.w600, 1.6),
      bodyLarge: style(t.base, FontWeight.w400, 1.43),
      bodyMedium: style(t.sm, FontWeight.w400, 1.67),
      bodySmall: style(
        t.xs,
        FontWeight.w400,
        1.6,
      ).copyWith(color: c.textSecondary),
      labelLarge: style(t.base, FontWeight.w500, 1.43),
      labelMedium: style(t.sm, FontWeight.w500, 1.67),
      labelSmall: style(t.xs, FontWeight.w500, 1.6),
    );
  }
}
