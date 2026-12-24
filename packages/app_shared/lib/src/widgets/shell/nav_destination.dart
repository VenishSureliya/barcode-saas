import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The tab screens the frame can show. A role decides which of them appear.
///
/// Cart and Account are real pages too, but they are reached from the frame's
/// controls rather than living in the tab bar, so they are not destinations.
enum NavSection { dashboard, inventory, reports, manage }

/// One entry in the rail and the phone tab bar.
@immutable
class NavDestination {
  const NavDestination(this.section, this.label, this.icon);

  final NavSection section;
  final String label;
  final IconData icon;
}

const NavDestination dashboardDestination = NavDestination(
  NavSection.dashboard,
  'Dashboard',
  LucideIcons.layoutDashboard,
);
const NavDestination inventoryDestination = NavDestination(
  NavSection.inventory,
  'Inventory',
  LucideIcons.boxes,
);
const NavDestination reportsDestination = NavDestination(
  NavSection.reports,
  'Reports',
  LucideIcons.chartColumn,
);
const NavDestination manageDestination = NavDestination(
  NavSection.manage,
  'Manage',
  LucideIcons.building2,
);

/// The navigation for one role.
///
/// An employee sells and reads the catalogue; running the business - people,
/// outlets, transfers - is the owner's. Both see the same reports, because money
/// visibility is the same for everyone in this tranche.
List<NavDestination> destinationsFor(BusinessRole role) => switch (role) {
  BusinessRole.owner => const <NavDestination>[
    dashboardDestination,
    inventoryDestination,
    reportsDestination,
    manageDestination,
  ],
  BusinessRole.employee => const <NavDestination>[
    dashboardDestination,
    inventoryDestination,
    reportsDestination,
  ],
};
