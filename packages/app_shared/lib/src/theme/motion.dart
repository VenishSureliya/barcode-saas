import 'package:flutter/widgets.dart';

/// Motion tokens for the whole app.
///
/// Durations follow Material 3 and the interaction rules in
/// `docs/DECISIONS.md`: 100 ms for direct feedback, 180 ms for transitions and
/// 260 ms for entrances. Nothing decorative runs on every rebuild, nothing
/// staggers, and everything collapses to an instant swap when the platform
/// asks for reduced motion.
abstract final class Motion {
  /// Press, hover and toggle feedback.
  static const Duration fast = Duration(milliseconds: 100);

  /// Default transition: nav switches, chip changes, fades.
  static const Duration base = Duration(milliseconds: 180);

  /// One-off entrances such as a chart drawing itself or a page settling.
  static const Duration slow = Duration(milliseconds: 260);

  /// Small utility easing, matching the Material 3 standard curve.
  static const Curve standard = Cubic(0.2, 0, 0, 1);

  /// Entrances that should settle rather than snap.
  static const Curve emphasized = Cubic(0.05, 0.7, 0.1, 1);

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
