import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// One entry in the rail and the phone tab bar.
///
/// The label doubles as the screen title in the placeholder section, so there
/// is exactly one name per destination.
@immutable
class NavDestination {
  const NavDestination(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// The app's five top-level destinations, in rail and tab order.
const List<NavDestination> appDestinations = <NavDestination>[
  NavDestination('Dashboard', LucideIcons.layoutDashboard),
  NavDestination('Inventory', LucideIcons.boxes),
  NavDestination('Sales', LucideIcons.shoppingCart),
  NavDestination('Suppliers', LucideIcons.truck),
  NavDestination('Reports', LucideIcons.chartColumn),
];
