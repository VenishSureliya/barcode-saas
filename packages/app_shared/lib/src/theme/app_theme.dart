import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Brand palette. Blue is the accent, red is reserved for problems
/// (out of stock, destructive actions, alerts).
abstract final class BrandColor {
  static const Color blue = Color(0xFF07366E);
  static const Color red = Color(0xFFD61C20);

  /// Blue lifted for dark surfaces, where `blue` is too close to the
  /// background to read.
  static const Color blueOnDark = Color(0xFF2E6BBF);

  /// An update waiting to install. The only amber in the app, so it reads as
  /// "worth a tap" without borrowing red, which stays reserved for problems.
  static const Color amber = Color(0xFF7A4D00);
  static const Color amberSurface = Color(0xFFFFF1C2);
  static const Color amberOnDark = Color(0xFFF3C868);
  static const Color amberSurfaceOnDark = Color(0xFF3B2E0B);
}

/// The app's single shadcn configuration.
///
/// Components read everything through `ShadTheme.of(context)`, so there is one
/// source of truth and no Material theme to keep in sync. Light is the default;
/// the top-bar toggle flips to [dark].
abstract final class AppTheme {
  static const BorderRadius radius = BorderRadius.all(Radius.circular(10));

  static ShadThemeData light() => ShadThemeData(
    brightness: Brightness.light,
    colorScheme: const ShadColorScheme(
      background: Color(0xFFF7F8FA),
      foreground: Color(0xFF0E1B2C),
      card: Color(0xFFFFFFFF),
      cardForeground: Color(0xFF0E1B2C),
      popover: Color(0xFFFFFFFF),
      popoverForeground: Color(0xFF0E1B2C),
      primary: BrandColor.blue,
      primaryForeground: Color(0xFFFFFFFF),
      secondary: Color(0xFFEAF0F8),
      secondaryForeground: BrandColor.blue,
      muted: Color(0xFFEEF1F5),
      mutedForeground: Color(0xFF5C6979),
      accent: Color(0xFFE6EEF9),
      accentForeground: BrandColor.blue,
      destructive: BrandColor.red,
      destructiveForeground: Color(0xFFFFFFFF),
      border: Color(0xFFE2E6EC),
      input: Color(0xFFDDE3EA),
      ring: BrandColor.blue,
      selection: BrandColor.blue,
    ),
    radius: radius,
  );

  static ShadThemeData dark() => ShadThemeData(
    brightness: Brightness.dark,
    colorScheme: const ShadColorScheme(
      background: Color(0xFF08111E),
      foreground: Color(0xFFE9EEF6),
      card: Color(0xFF0E1A2B),
      cardForeground: Color(0xFFE9EEF6),
      popover: Color(0xFF0E1A2B),
      popoverForeground: Color(0xFFE9EEF6),
      primary: BrandColor.blueOnDark,
      primaryForeground: Color(0xFFFFFFFF),
      secondary: Color(0xFF16243A),
      secondaryForeground: Color(0xFFD7E4F5),
      muted: Color(0xFF16243A),
      mutedForeground: Color(0xFF93A0B4),
      accent: Color(0xFF1B2C45),
      accentForeground: Color(0xFFE9EEF6),
      destructive: BrandColor.red,
      destructiveForeground: Color(0xFFFFFFFF),
      border: Color(0xFF1E2C42),
      input: Color(0xFF243450),
      ring: Color(0xFF6EA3DE),
      selection: BrandColor.blueOnDark,
    ),
    radius: radius,
  );
}

/// 4px spacing steps. Use these instead of literal numbers so layout changes
/// stay a one-file edit.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

/// Categorical colours for charts: one blue ramp drawn from the brand, so
/// charts stay on-palette and red keeps its "something is wrong" meaning.
abstract final class ChartPalette {
  static const List<Color> light = <Color>[
    Color(0xFF07366E),
    Color(0xFF2F6BB0),
    Color(0xFF6E9FD6),
    Color(0xFFA9C7E8),
    Color(0xFFCBD9EA),
  ];

  static const List<Color> dark = <Color>[
    Color(0xFF8FB6E6),
    Color(0xFF6A97CE),
    Color(0xFF4A78AE),
    Color(0xFF35608F),
    Color(0xFF26476B),
  ];

  static List<Color> of(BuildContext context) =>
      ShadTheme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Named text roles, so screens read `theme.metric` instead of stacking
/// `copyWith` calls at every call site.
extension DashTypography on ShadThemeData {
  Color get fg => colorScheme.foreground;

  TextStyle get pageTitle =>
      textTheme.h2.copyWith(color: fg, letterSpacing: -0.6);

  TextStyle get cardTitle =>
      textTheme.large.copyWith(color: fg, fontWeight: FontWeight.w600);

  TextStyle get metric =>
      textTheme.h3.copyWith(color: fg, fontWeight: FontWeight.w600);

  TextStyle get body => textTheme.small.copyWith(color: fg);

  TextStyle get bodyStrong =>
      textTheme.small.copyWith(color: fg, fontWeight: FontWeight.w500);

  TextStyle get muted =>
      textTheme.small.copyWith(color: colorScheme.mutedForeground);

  TextStyle get tiny => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    fontSize: 12,
    height: 16 / 12,
  );
}
