import 'package:flutter/widgets.dart';

/// Motion tokens for the whole app.
///
/// The vocabulary is small on purpose: feedback is immediate, transitions are
/// quick, and the one long duration is reserved for a page's single entrance.
/// Nothing decorative runs on every rebuild, and everything collapses to an
/// instant swap when the platform asks for reduced motion.
abstract final class Motion {
  /// Press, hover and toggle feedback.
  static const Duration fast = Duration(milliseconds: 120);

  /// Default transition: nav switches, chip changes, fades.
  static const Duration base = Duration(milliseconds: 220);

  /// One-off entrances such as a chart drawing itself, or a control settling.
  static const Duration slow = Duration(milliseconds: 340);

  /// A page's staggered reveal. Long enough to be felt, short enough that a
  /// person never waits for the interface.
  static const Duration reveal = Duration(milliseconds: 680);

  /// Small utility easing, matching the Material 3 standard curve.
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// Entrances that should settle rather than snap.
  static const Curve emphasized = Cubic(0.05, 0.7, 0.1, 1);

  /// A slow, symmetric ground curve: no overshoot, no bounce. Used for reveals
  /// and for anything that travels a distance.
  static const Curve ground = Cubic(0.45, 0, 0.55, 1);

  /// True when the OS or browser asks for reduced motion.
  ///
  /// Android's "Remove animations" sets [MediaQueryData.disableAnimations];
  /// iOS exposes the same intent through its own accessibility features.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  /// A duration that becomes [Duration.zero] under reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}
