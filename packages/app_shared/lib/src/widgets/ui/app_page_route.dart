import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// The app's page transition: a short fade with 2 % of upward travel.
///
/// Defined once so a page opened by the router inside the frame and a page
/// pushed over the whole app arrive the same way. Reduced motion drops the
/// animation and only the page changes.
Widget appPageTransition(
  BuildContext context,
  Animation<double> animation,
  Widget child,
) {
  if (Motion.reduced(context)) return child;

  final Animation<double> eased = CurvedAnimation(
    parent: animation,
    curve: Motion.standard,
  );
  return FadeTransition(
    opacity: eased,
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.02),
        end: Offset.zero,
      ).animate(eased),
      child: child,
    ),
  );
}

/// Pushes a page over the whole app, for the screens that must not share the
/// frame: the camera viewfinder and the sign-in flow.
Route<T> appPageRoute<T>(Widget page) {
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
    ) => appPageTransition(context, animation, child),
  );
}
