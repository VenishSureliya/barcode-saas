import 'package:material_ui/material_ui.dart';

/// Design tokens ported from Astryx `@astryxdesign/theme-neutral` 0.7.17.
///
/// Astryx ships React 19 + StyleX components, so Flutter cannot consume its
/// widgets. What it *can* consume is the design language: these are the same
/// values its CSS custom properties resolve to. Keep this file the single
/// source of truth for colour, radius, spacing and type.
///
/// Source: https://unpkg.com/@astryxdesign/theme-neutral/dist/theme.css
abstract final class Astryx {
  /// Astryx body/heading family. Bundle the font under `fonts/` and register
  /// it in pubspec to match exactly; until then the platform font is used.
  static const String fontFamily = 'Figtree';

  // Radius scale.
  static const double radiusInner = 6;
  static const double radiusElement = 10;
  static const double radiusContainer = 12;
  static const double radiusPage = 28;

  // Spacing scale: Astryx `--spacing-N` on a 4px base.
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;

  static const AstryxColors light = AstryxColors(
    backgroundBody: Color(0xFFF1F1F1),
    backgroundSurface: Color(0xFFFFFFFF),
    backgroundCard: Color(0xFFFFFFFF),
    backgroundMuted: Color(0xFFF1F1F1),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xFF474747),
    textDisabled: Color(0xFF919191),
    accent: Color(0xFF1B1B1B),
    onAccent: Color(0xFFFFFFFF),
    accentMuted: Color(0xFFD4D4D4),
    border: Color(0x14000000),
    borderEmphasized: Color(0xFFD4D4D4),
    overlay: Color(0x80000000),
    skeleton: Color(0xFFD4D4D4),
    info: Color(0xFF0074E2),
    success: Color(0xFF198100),
    warning: Color(0xFFFFCE2F),
    error: Color(0xFFC9303A),
    infoMuted: Color(0xFFB9D7FF),
    successMuted: Color(0xFFBCE0BB),
    warningMuted: Color(0xFFFAE19E),
    errorMuted: Color(0xFFFFC4BE),
    textInfo: Color(0xFF0067CE),
    textSuccess: Color(0xFF2F7D33),
    textWarning: Color(0xFF836700),
    textError: Color(0xFFC0262C),
  );

  static const AstryxColors dark = AstryxColors(
    backgroundBody: Color(0xFF1B1B1B),
    backgroundSurface: Color(0xFF262626),
    backgroundCard: Color(0xFF1B1B1B),
    backgroundMuted: Color(0xFF1B1B1B),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF9E9E9E),
    textDisabled: Color(0xFF525252),
    accent: Color(0xFFF1F1F1),
    onAccent: Color(0xFF111111),
    accentMuted: Color(0xFF474747),
    border: Color(0x1AFFFFFF),
    borderEmphasized: Color(0xFF525252),
    overlay: Color(0xCC000000),
    skeleton: Color(0xFF525252),
    info: Color(0xFF6D9CFE),
    success: Color(0xFF64AF4C),
    warning: Color(0xFFFFCE2F),
    error: Color(0xFFFF705D),
    infoMuted: Color(0x3D88BCFF),
    successMuted: Color(0x3D90CA90),
    warningMuted: Color(0x3DE2B623),
    errorMuted: Color(0x3DFF9890),
    textInfo: Color(0xFFA1CAFF),
    textSuccess: Color(0xFF90CA90),
    textWarning: Color(0xFFEEC448),
    textError: Color(0xFFFFAEA7),
  );
}

/// Semantic colour roles shared by every Astryx theme.
class AstryxColors {
  const AstryxColors({
    required this.backgroundBody,
    required this.backgroundSurface,
    required this.backgroundCard,
    required this.backgroundMuted,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.accent,
    required this.onAccent,
    required this.accentMuted,
    required this.border,
    required this.borderEmphasized,
    required this.overlay,
    required this.skeleton,
    required this.info,
    required this.success,
    required this.warning,
    required this.error,
    required this.infoMuted,
    required this.successMuted,
    required this.warningMuted,
    required this.errorMuted,
    required this.textInfo,
    required this.textSuccess,
    required this.textWarning,
    required this.textError,
  });

  final Color backgroundBody;
  final Color backgroundSurface;
  final Color backgroundCard;
  final Color backgroundMuted;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color accent;
  final Color onAccent;
  final Color accentMuted;
  final Color border;
  final Color borderEmphasized;
  final Color overlay;
  final Color skeleton;
  final Color info;
  final Color success;
  final Color warning;
  final Color error;
  final Color infoMuted;
  final Color successMuted;
  final Color warningMuted;
  final Color errorMuted;
  final Color textInfo;
  final Color textSuccess;
  final Color textWarning;
  final Color textError;
}

/// Astryx type scale.
///
/// Astryx deliberately scales text up on coarse-pointer (touch) devices; both
/// ramps are reproduced here rather than approximated.
class AstryxType {
  const AstryxType({
    required this.xs4,
    required this.xs3,
    required this.xs2,
    required this.xs,
    required this.sm,
    required this.base,
    required this.lg,
    required this.xl,
    required this.xl2,
    required this.xl3,
    required this.xl4,
    required this.xl5,
  });

  /// Pointer-fine ramp (desktop/web).
  static const AstryxType desktop = AstryxType(
    xs4: 6,
    xs3: 7,
    xs2: 8,
    xs: 10,
    sm: 12,
    base: 14,
    lg: 17,
    xl: 20,
    xl2: 24,
    xl3: 29,
    xl4: 35,
    xl5: 42,
  );

  /// Coarse-pointer ramp (touch devices).
  static const AstryxType touch = AstryxType(
    xs4: 7,
    xs3: 8,
    xs2: 10,
    xs: 12,
    sm: 14,
    base: 16,
    lg: 19,
    xl: 22,
    xl2: 26,
    xl3: 30,
    xl4: 36,
    xl5: 42,
  );

  final double xs4;
  final double xs3;
  final double xs2;
  final double xs;
  final double sm;
  final double base;
  final double lg;
  final double xl;
  final double xl2;
  final double xl3;
  final double xl4;
  final double xl5;
}
