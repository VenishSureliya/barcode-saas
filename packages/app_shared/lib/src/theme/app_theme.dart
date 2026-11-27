import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The app's single shadcn configuration.
///
/// Components read everything through `ShadTheme.of(context)`, so there is one
/// source of truth and no Material theme to keep in sync. Swap the colour
/// scheme below for any of the 13 shadcn palettes (zinc, slate, stone, ...)
/// without touching a widget.
abstract final class AppTheme {
  static const BorderRadius radius = BorderRadius.all(Radius.circular(10));

  static ShadThemeData light() => ShadThemeData(
    brightness: Brightness.light,
    colorScheme: const ShadNeutralColorScheme.light(),
    radius: radius,
  );

  static ShadThemeData dark() => ShadThemeData(
    brightness: Brightness.dark,
    colorScheme: const ShadNeutralColorScheme.dark(),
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
