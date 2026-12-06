import 'package:flutter/widgets.dart';

import '../../theme/motion.dart';

/// Pushes a full page with the app's own transition.
///
/// There is no router: a product form, a stock movement and a product detail
/// page are stacked on the navigator directly. A plain [MaterialPageRoute]
/// would bring Material's fade-up, so the transition is defined once here and
/// every page uses it. Reduced motion drops the animation and only the page
/// changes.
Route<T> appPageRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.base,
    pageBuilder: (
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
    ) => page,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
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
        },
  );
}
