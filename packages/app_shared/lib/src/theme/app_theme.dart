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
  /// colour: on the ink background it measures below the body-text floor.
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

  /// The warm paper the whole app sits on. Neutrals are tinted toward cream
  /// rather than grey, so a screen reads as a printed page instead of a
  /// spreadsheet.
  static const Color paper = Color(0xFFF7F3EB);
  static const Color paperRaised = Color(0xFFFFFDF8);
  static const Color paperEdge = Color(0xFFE4DDD1);
  static const Color paperInk = Color(0xFF101A24);

  static const Color ink = Color(0xFF0B1118);
  static const Color inkRaised = Color(0xFF121A23);
  static const Color inkEdge = Color(0xFF232D38);
}

/// The app's single shadcn configuration.
///
/// Components read everything through `ShadTheme.of(context)`, so there is one
/// source of truth and no Material theme to keep in sync. Light is the default;
/// the top-bar toggle flips to [dark].
abstract final class AppTheme {
  /// shadcn_ui ships Geist as a variable font, so the whole app already has a
  /// modern grotesque without a second font asset.
  static const String fontFamily = 'packages/shadcn_ui/Geist';

  /// The corner every control shares: buttons, inputs, rows, chips.
  static const double corner = 12;

  /// The height every single-line control shares — text box, scan field,
  /// button, icon button — so a field and the button beside it line up exactly
  /// wherever they sit on a screen. Multi-line boxes grow from here.
  static const double controlHeight = 48;

  /// The text box line sits at 24 px between two 12 px paddings, so a
  /// single-line field is exactly [controlHeight] with equal space above and
  /// below. Without this the input's inherited 1.55 line height left a few
  /// pixels of dead space under the glyphs.
  static const double inputLineHeight = 24 / 14.5;
  static const double inputVerticalPadding = (controlHeight - 24) / 2;

  /// Cards, panels and tiles. Softer than a control so the chrome reads as
  /// layered paper rather than a stack of boxes.
  static const double panelCorner = 20;

  /// Dialogs and sheets: one step softer again than a panel.
  static const double dialogCorner = 26;

  /// Control corners as a [BorderRadius].
  ///
  /// This is only a *size*: the shape that paints it is
  /// [RoundedSuperellipseBorder], whose continuous curve is what makes the
  /// corners read as soft rather than as quarter circles.
  static const BorderRadius radius = BorderRadius.all(Radius.circular(corner));

  /// Panel corners as a [BorderRadius].
  static const BorderRadius panelRadius = BorderRadius.all(
    Radius.circular(panelCorner),
  );

  /// Dialog corners as a [BorderRadius].
  static const BorderRadius dialogRadius = BorderRadius.all(
    Radius.circular(dialogCorner),
  );

  /// The same colour, invisible.
  ///
  /// A fade has to start from the colour it is fading *to*. Starting from
  /// `Colors.transparent` — which is transparent **black** — makes
  /// [Color.lerp] walk the red, green and blue channels as well as the alpha,
  /// so every hover on the light paper passed through a dark grey frame before
  /// settling: a blink with no reason for one.
  static Color hidden(Color color) => color.withValues(alpha: 0);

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
      shape: squircle(
        radius: radius ?? panelRadius,
        color: borderColor,
        width: borderWidth,
      ),
      shadows: shadows,
    );
  }

  static const ShadColorScheme _lightScheme = ShadColorScheme(
    background: BrandColor.paper,
    foreground: BrandColor.paperInk,
    card: BrandColor.paperRaised,
    cardForeground: BrandColor.paperInk,
    popover: BrandColor.paperRaised,
    popoverForeground: BrandColor.paperInk,
    primary: BrandColor.blue,
    primaryForeground: Color(0xFFFFFDF8),
    secondary: Color(0xFFEEE8DC),
    secondaryForeground: BrandColor.blue,
    muted: Color(0xFFEFEAE0),
    mutedForeground: Color(0xFF596573),
    accent: Color(0xFFEDE7DB),
    accentForeground: BrandColor.paperInk,
    destructive: BrandColor.red,
    destructiveForeground: Color(0xFFFFFDF8),
    border: BrandColor.paperEdge,
    input: Color(0xFFD8D0C2),
    ring: BrandColor.blue,
    selection: BrandColor.blue,
  );

  static const ShadColorScheme _darkScheme = ShadColorScheme(
    background: BrandColor.ink,
    foreground: Color(0xFFF0EBE2),
    card: BrandColor.inkRaised,
    cardForeground: Color(0xFFF0EBE2),
    popover: BrandColor.inkRaised,
    popoverForeground: Color(0xFFF0EBE2),
    primary: BrandColor.blueOnDark,
    primaryForeground: Color(0xFFFFFFFF),
    secondary: Color(0xFF1B2632),
    secondaryForeground: Color(0xFFDCE6F2),
    muted: Color(0xFF19222C),
    mutedForeground: Color(0xFFA0AAB5),
    accent: Color(0xFF1F2B37),
    accentForeground: Color(0xFFF0EBE2),
    destructive: BrandColor.red,
    destructiveForeground: Color(0xFFFDF4EF),
    border: BrandColor.inkEdge,
    input: Color(0xFF2C3846),
    ring: Color(0xFF6EA3DE),
    selection: BrandColor.blueOnDark,
  );

  static ShadThemeData light() => _theme(_lightScheme, dark: false);

  static ShadThemeData dark() => _theme(_darkScheme, dark: true);

  /// One text style in the app's family, so no role silently falls back to the
  /// platform default.
  static TextStyle _text({
    required double size,
    required FontWeight weight,
    double height = 1.4,
    double letterSpacing = 0,
    List<FontFeature>? features,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: features,
    );
  }

  /// The whole type scale: a light display voice for headings, a quiet body
  /// voice for prose, and tabular figures for every number.
  ///
  /// Weights stop at 600. A stock app is dense with numbers, and a wall of bold
  /// type reads as shouting; hierarchy comes from size and space instead.
  static ShadTextTheme _textTheme(ShadColorScheme scheme) {
    const List<FontFeature> tabular = <FontFeature>[
      FontFeature.tabularFigures(),
    ];

    return ShadTextTheme.custom(
      family: fontFamily,
      h1Large: _text(
        size: 46,
        weight: FontWeight.w300,
        height: 1.02,
        letterSpacing: -1.8,
      ),
      h1: _text(
        size: 40,
        weight: FontWeight.w300,
        height: 1.05,
        letterSpacing: -1.5,
        features: tabular,
      ),
      h2: _text(
        size: 34,
        weight: FontWeight.w300,
        height: 1.1,
        letterSpacing: -1.1,
      ),
      h3: _text(
        size: 26,
        weight: FontWeight.w400,
        height: 1.12,
        letterSpacing: -0.6,
        features: tabular,
      ),
      h4: _text(
        size: 20,
        weight: FontWeight.w500,
        height: 1.3,
        letterSpacing: -0.3,
      ),
      p: _text(size: 14.5, weight: FontWeight.w400, height: 1.55),
      blockquote: _text(size: 17, weight: FontWeight.w300, height: 1.5),
      table: _text(size: 13.5, weight: FontWeight.w400, height: 1.4),
      list: _text(size: 14.5, weight: FontWeight.w400, height: 1.5),
      lead: _text(size: 18, weight: FontWeight.w300, height: 1.45),
      large: _text(
        size: 17,
        weight: FontWeight.w500,
        height: 1.35,
        letterSpacing: -0.2,
      ),
      small: _text(size: 14.5, weight: FontWeight.w400, height: 1.55),
      muted: TextStyle(
        fontFamily: fontFamily,
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        height: 1.55,
        color: scheme.mutedForeground,
      ),
    );
  }

  /// The squircle decoration every shadcn control paints through
  /// [ShadDecorator].
  ///
  /// The package's outward focus ring is always a circular rounded rectangle,
  /// so it is turned off and the ring is drawn as a squircle [focusedBorder]
  /// instead. A focused control keeps its fill; only the outline changes.
  /// A control's squircle outline with the stroke outside its box, so a
  /// component can ask for a different border colour without changing height.
  static ShadDecoration controlDecoration({
    Color? borderColor,
    double borderWidth = 1,
    Color? focusColor,
    Color? errorColor,
    BorderRadiusGeometry? radius,
  }) => _control(
    borderColor: borderColor,
    borderWidth: borderWidth,
    focusColor: focusColor,
    errorColor: errorColor,
    radius: radius,
  );

  static ShadDecoration _control({
    Color? borderColor,
    double borderWidth = 0,
    Color? focusColor,
    Color? errorColor,
    BorderRadiusGeometry? radius,
  }) {
    final BorderRadiusGeometry shapeRadius = radius ?? AppTheme.radius;
    // The stroke sits outside the control's box. An inside stroke adds its
    // width to the shape's layout padding in Flutter's shape decoration, which
    // made a 48 px outlined button two pixels taller than a filled one and made
    // it jump again on focus. Keeping the stroke outside means every control's
    // painted height is the height it was given.
    ShadBorderSide side(Color? color, double width) => ShadBorderSide(
      color: color,
      width: width,
      strokeAlign: BorderSide.strokeAlignOutside,
    );
    return ShadDecoration(
      border: ShadRoundedSuperellipseBorder(
        side: side(borderColor, borderWidth),
        radius: shapeRadius,
      ),
      focusedBorder: ShadRoundedSuperellipseBorder(
        side: side(focusColor, 2),
        radius: shapeRadius,
      ),
      errorBorder: ShadRoundedSuperellipseBorder(
        side: side(errorColor, 2),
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
      textTheme: _textTheme(scheme),
      buttonSizesTheme: const ShadButtonSizesTheme(
        icon: ShadButtonSizeTheme(
          height: controlHeight,
          width: controlHeight,
          padding: EdgeInsets.zero,
        ),
      ),
      primaryButtonTheme: ShadButtonTheme(
        height: controlHeight,
        decoration: _control(focusColor: ring),
      ),
      secondaryButtonTheme: ShadButtonTheme(
        height: controlHeight,
        decoration: _control(focusColor: ring),
      ),
      destructiveButtonTheme: ShadButtonTheme(
        height: controlHeight,
        decoration: _control(focusColor: ring),
      ),
      outlineButtonTheme: ShadButtonTheme(
        height: controlHeight,
        // shadcn draws outline and ghost labels in `primary`, which is a button
        // fill on dark. Use the lighter link blue so the label clears 4.5:1.
        foregroundColor: dark ? BrandColor.linkOnDark : null,
        hoverForegroundColor: dark ? const Color(0xFFF0EBE2) : null,
        decoration: _control(
          borderColor: dark ? scheme.input : scheme.border,
          borderWidth: 1,
          focusColor: ring,
          errorColor: scheme.destructive,
        ),
      ),
      ghostButtonTheme: ShadButtonTheme(
        height: controlHeight,
        foregroundColor: dark ? BrandColor.linkOnDark : null,
        hoverForegroundColor: dark ? const Color(0xFFF0EBE2) : null,
        decoration: _control(focusColor: ring),
      ),
      linkButtonTheme: ShadButtonTheme(
        height: controlHeight,
        decoration: _control(focusColor: ring, errorColor: scheme.destructive),
      ),
      inputTheme: ShadInputTheme(
        // One height and one padding for every text box: the outer box is at
        // least [controlHeight] tall, and the 24 px line sits between two
        // equal 12 px paddings instead of floating near the top.
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: inputVerticalPadding,
        ),
        style: const TextStyle(height: inputLineHeight),
        placeholderStyle: const TextStyle(height: inputLineHeight),
        constraints: const BoxConstraints(minHeight: controlHeight),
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
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double huge = 48;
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

  bool get _dark => brightness == Brightness.dark;

  /// Red for text and icons. In dark mode the base brand red is a fill colour
  /// only; this lifts it until it clears the body-text floor.
  Color get dangerText =>
      _dark ? BrandColor.redOnDark : colorScheme.destructive;

  /// Blue for inline links and text actions, readable on both surfaces.
  Color get link => _dark ? BrandColor.linkOnDark : colorScheme.primary;

  /// A barely-tinted blue. Only for small inset surfaces - a scanner viewport,
  /// a key chip - never for a page-sized block: the accent hue has to stay a
  /// minority of a screen, or a 60-30-10 page reads as a blue page.
  Color get wash => _dark ? const Color(0xFF16222E) : const Color(0xFFE9EEF5);

  /// A warm neutral fill for the quietest layer: nav rail, table headers.
  Color get quiet => _dark ? const Color(0xFF0F161E) : const Color(0xFFF2EDE3);

  /// The largest voice on a screen: a greeting, an editorial statement.
  TextStyle get display =>
      textTheme.h1Large.copyWith(color: fg, fontWeight: FontWeight.w300);

  /// A page heading. Light, tight and large - the reason a screen reads as an
  /// article rather than as a toolbar.
  TextStyle get pageTitle =>
      textTheme.h2.copyWith(color: fg, fontWeight: FontWeight.w300);

  TextStyle get cardTitle => textTheme.large.copyWith(
    color: fg,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.2,
  );

  /// Headline numbers use tabular figures so 1,248 and 11,998 keep the same
  /// digit widths while values change.
  TextStyle get metric => textTheme.h3.copyWith(
    color: fg,
    fontWeight: FontWeight.w400,
    height: 1.04,
    letterSpacing: -0.8,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  TextStyle get body => textTheme.small.copyWith(color: fg);

  /// A short paragraph set above body size: an intro, a statement of scope.
  TextStyle get lead => textTheme.lead.copyWith(color: fg, height: 1.4);

  TextStyle get bodyStrong =>
      textTheme.small.copyWith(color: fg, fontWeight: FontWeight.w500);

  TextStyle get muted => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    height: 1.55,
  );

  TextStyle get tiny => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    fontSize: 12.5,
    height: 1.45,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  /// Label above a value: ledger rows and panel eyebrows. Sentence case with
  /// letter-spacing rather than uppercase, so it stays quiet next to the
  /// sentence-case copy everywhere else.
  TextStyle get eyebrow => textTheme.small.copyWith(
    color: colorScheme.mutedForeground,
    fontSize: 10.5,
    height: 1.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
  );

  /// The one number a screen is built around. Tabular, so a changing value does
  /// not shift the layout as its digits move.
  TextStyle get hero => textTheme.h1.copyWith(
    color: fg,
    fontWeight: FontWeight.w300,
    height: 1,
    letterSpacing: -1.6,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );

  /// A number inside a ledger row: fixed-width digits, weight equal to the
  /// label beside it so the column reads as a column.
  TextStyle get figure => textTheme.small.copyWith(
    color: fg,
    fontWeight: FontWeight.w500,
    height: 1.3,
    fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
  );
}
