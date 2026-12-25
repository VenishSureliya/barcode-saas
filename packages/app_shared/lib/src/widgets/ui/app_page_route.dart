import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// The app's page transition: the old page clears to paper, then the new page
/// settles in with a short fade and a small upward travel.
///
/// A plain cross-fade on an opaque route draws both pages on top of one
/// another for a frame or two, which reads as the old content bleeding through
/// the new one. Here the outgoing page leaves in the first 45 % and the
/// incoming page arrives in the rest, so the two never share the frame.
///
/// Defined once so a page opened by the router inside the frame and a page
/// pushed over the whole app arrive the same way. Reduced motion drops the
/// animation and only the page changes.
Widget appPageTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child, {
  Curve curve = Motion.standard,
  double travel = 0.02,
}) {
  if (Motion.reduced(context)) return child;

  const double handoff = 0.45;

  double enter(double value) => curve.transform(
    ((value - handoff) / (1 - handoff)).clamp(0.0, 1.0).toDouble(),
  );

  double leave(double value) =>
      Motion.standard.transform((value / handoff).clamp(0.0, 1.0).toDouble());

  return AnimatedBuilder(
    animation: Listenable.merge(<Listenable>[animation, secondaryAnimation]),
    child: child,
    builder: (BuildContext context, Widget? child) {
      final double arrival = enter(animation.value);
      final double exit = leave(secondaryAnimation.value);
      return Opacity(
        opacity: arrival * (1 - exit),
        child: FractionalTranslation(
          translation: Offset(0, (1 - arrival) * travel),
          child: child,
        ),
      );
    },
  );
}

/// Pushes a page over the whole app, for the screens that must not share the
/// frame: the camera viewfinder and the sign-in flow.
PageRoute<T> appPageRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.base,
    pageBuilder: (
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
    ) => page,
    transitionsBuilder: (
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child,
    ) => appPageTransition(context, animation, secondaryAnimation, child),
  );
}
