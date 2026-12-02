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

  /// Red lifted for dark surfaces. `red` is a fill colour there, not a text
  /// colour: on `#0E1A2B` it measures 3.37:1, below the 4.5:1 body-text floor.
  static const Color redOnDark = Color(0xFFFF7A7D);

  /// Blue for links and inline actions on dark surfaces. Same reason as
  /// [redOnDark]: `blueOnDark` is a button fill, not body text.
  static const Color linkOnDark = Color(0xFF8FB6E6);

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
  /// The corner every control shares: buttons, inputs, rows, chips.
  static const double corner = 10;

  /// Control corners as a [BorderRadius].
  ///
  /// This is only a *size*: the shape that paints it is
  /// [RoundedSuperellipseBorder], whose continuous curve is what makes the
  /// corners read as soft rather than as quarter circles.
  static const BorderRadius radius = BorderRadius.all(Radius.circular(corner));

  /// A squircle outline, optionally stroked.
  ///
  /// Pills and circles pass a radius at or above half the short side; the
  /// superellipse clamps to a stadium, so the capsule geometry is unchanged.
  static RoundedSuperellipseBorder squircle({
    BorderRadiusGeometry? radius,
    Color? color,
    double width = 1,
  }) {
    return RoundedSuperellipseBorder(
      side: color == null
          ? BorderSide.none
          : BorderSide(color: color, width: width),
      borderRadius: radius ?? AppTheme.radius,
    );
  }

  /// A filled surface with a squircle outline. The one decoration used by
  /// panels, dialogs, toasts, tiles and every row that had a rounded box.
  static ShapeDecoration surface({
    required Color color,
    Color? borderColor,
    BorderRadiusGeometry? radius,
    List<BoxShadow> shadows = const <BoxShadow>[],
    double borderWidth = 1,
  }) {
    return ShapeDecoration(
      color: color,
      shape: squircle(radius: radius, color: borderColor, width: borderWidth),
      shadows: shadows,
    );
  }

  static const ShadColorScheme _lightScheme = ShadColorScheme(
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
  );

  static const ShadColorScheme _darkScheme = ShadColorScheme(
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
  );

  static ShadThemeData light() => _theme(_lightScheme, dark: false);

  static ShadThemeData dark() => _theme(_darkScheme, dark: true);

  /// The squircle decoration every shadcn control paints through
  /// [ShadDecorator].
  ///
  /// The package's outward focus ring is always a circular rounded rectangle,
  /// so it is turned off and the ring is drawn as a squircle [focusedBorder]
  /// instead. A focused control keeps its fill; only the outline changes.
  static ShadDecoration _control({
    Color? borderColor,
    double borderWidth = 0,
    Color? focusColor,
    Color? errorColor,
    BorderRadiusGeometry? radius,
  }) {
    final BorderRadiusGeometry shapeRadius = radius ?? AppTheme.radius;
    return ShadDecoration(
      border: ShadRoundedSuperellipseBorder(
        side: ShadBorderSide(color: borderColor, width: borderWidth),
        radius: shapeRadius,
      ),
      focusedBorder: ShadRoundedSuperellipseBorder(
        side: ShadBorderSide(color: focusColor, width: 2),
        radius: shapeRadius,
      ),
      errorBorder: ShadRoundedSuperellipseBorder(
        side: ShadBorderSide(color: errorColor, width: 2),
        radius: shapeRadius,
      ),
      secondaryFocusedBorder: ShadBorder.none,
    );
  }

  static ShadThemeData _theme(ShadColorScheme scheme, {required bool dark}) {
    final Color ring = scheme.ring;

    return ShadThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: scheme,
      radius: radius,
      primaryButtonTheme: ShadButtonTheme(
        decoration: _control(focusColor: ring),
      ),
      secondaryButtonTheme: ShadButtonTheme(
        decoration: _control(focusColor: ring),
      ),
      destructiveButtonTheme: ShadButtonTheme(
        decoration: _control(focusColor: ring),
      ),
      outlineButtonTheme: ShadButtonTheme(
        // shadcn draws outline and ghost labels in `primary`, which is a button
        // fill on dark. Use the lighter link blue so the label clears 4.5:1.
        foregroundColor: dark ? BrandColor.linkOnDark : null,
        hoverForegroundColor: dark ? const Color(0xFFE9EEF6) : null,
        decoration: _control(
          borderColor: scheme.input,
          borderWidth: 1,
          focusColor: ring,
          errorColor: scheme.destructive,
        ),
      ),
      ghostButtonTheme: ShadButtonTheme(
        foregroundColor: dark ? BrandColor.linkOnDark : null,
        hoverForegroundColor: dark ? const Color(0xFFE9EEF6) : null,
        decoration: _control(focusColor: ring),
      ),
      linkButtonTheme: ShadButtonTheme(
        decoration: _control(focusColor: ring, errorColor: scheme.destructive),
      ),
      inputTheme: ShadInputTheme(
        decoration: _control(
          borderColor: scheme.border,
          borderWidth: 1,
          focusColor: ring,
          errorColor: scheme.destructive,
        ),
      ),
      switchTheme: ShadSwitchTheme(
        decoration: _control(
          focusColor: ring,
          // Track corners stay a capsule: half the 24 px height.
          radius: BorderRadius.circular(999),
        ),
      ),
      checkboxTheme: ShadCheckboxTheme(
        decoration: _control(
          borderColor: scheme.primary,
          borderWidth: 1,
          focusColor: ring,
        ),
      ),
      tooltipTheme: ShadTooltipTheme(
        decoration: ShadDecoration(
          border: ShadRoundedSuperellipseBorder(
            side: ShadBorderSide(color: scheme.border, width: 0),
            radius: radius,
          ),
        ),
      ),
      // Kept for completeness: the app no longer uses ShadCard, ShadDialog or
      // ShadToast directly, because those paint their own BoxDecoration.
      // The component themes above cover every ShadDecorator surface.
    );
  }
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

  /// Red for text and icons. In dark mode the base brand red is a fill colour
  /// only; this lifts it to 6.9:1 against the dark card.
  Color get dangerText => brightness == Brightness.dark
      ? BrandColor.redOnDark
      : colorScheme.destructive;

  /// Blue for inline links and text actions, readable on both surfaces.
  Color get link => brightness == Brightness.dark
      ? BrandColor.linkOnDark
      : colorScheme.primary;

  /// A barely-tinted blue surface. Used for the one panel that should lead a
  /// page, so the eye lands there before it starts reading cards.
  Color get wash => brightness == Brightness.dark
      ? const Color(0xFF13253C)
      : const Color(0xFFEFF4FB);

  TextStyle get pageTitle =>
      textTheme.h2.copyWith(color: fg, letterSpacing: -0.6);

  TextStyle get cardTitle =>
      textTheme.large.copyWith(color: fg, fontWeight: FontWeight.w600);

  /// Headline numbers use tabular figures so 1,248 and 11,998 keep the same
  /// digit widths while values change.
  TextStyle get metric => textTheme.h3.copyWith(
    color: fg,
    fontWeight: FontWeight.w600,
    height: 1.05,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  TextStyle get body => textTheme.small.copyWith(color: fg);

  TextStyle get bodyStrong =>
      textTheme.small.copyWith(color: fg, fontWeight: FontWeight.w500);

  TextStyle get muted =>
      textTheme.small.copyWith(color: colorScheme.mutedForeground);

  TextStyle get tiny => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    fontSize: 12,
    height: 16 / 12,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  /// Label above a value: ledger rows and panel eyebrows. Sentence case with
  /// letter-spacing rather than uppercase, so it stays quiet next to the
  /// sentence-case copy everywhere else.
  TextStyle get eyebrow => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    fontSize: 11,
    height: 1.4,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.35,
  );

  /// The one number a screen is built around. Tabular, so a changing value does
  /// not shift the layout as its digits move.
  TextStyle get hero => textTheme.h1.copyWith(
    color: fg,
    fontWeight: FontWeight.w600,
    height: 1,
    letterSpacing: -1.4,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  /// A number inside a ledger row: fixed-width digits, weight equal to the
  /// label beside it so the column reads as a column.
  TextStyle get figure => textTheme.small.copyWith(
    color: fg,
    fontWeight: FontWeight.w600,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}
