import 'package:flutter/widgets.dart';

/// Marks the subtree below a routed page's back scope.
///
/// A form mounted inside the router may let the route-level back scope ask its
/// discard question once, instead of both the route and the form reacting to
/// the same system back event.
class RouteLeaveGuard extends InheritedWidget {
  const RouteLeaveGuard({required super.child, super.key});

  static bool isManaged(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RouteLeaveGuard>() != null;

  @override
  bool updateShouldNotify(RouteLeaveGuard oldWidget) => false;
}

/// The active unsaved-changes guard for the page on screen.
///
/// It is a small registry rather than a provider because the guard belongs to
/// the current route, not to business data, and the router sits above the
/// provider scope for the page's local state.
abstract final class LeaveGuard {
  static Future<bool> Function()? _active;
  static bool _confirming = false;

  static void register(Future<bool> Function() confirm) {
    _active = confirm;
  }

  static void unregister(Future<bool> Function() confirm) {
    if (identical(_active, confirm)) _active = null;
  }

  /// Returns true when leaving is allowed. A second back gesture while the
  /// confirmation is already open is ignored rather than stacking dialogs.
  static Future<bool> confirm() async {
    final Future<bool> Function()? active = _active;
    if (active == null) return true;
    if (_confirming) return false;
    _confirming = true;
    try {
      return await active();
    } finally {
      _confirming = false;
    }
  }
}
