import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The screens the frame can show. A role decides which of them appear.
enum NavSection { dashboard, sales, inventory, reports, team, outlets }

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
const NavDestination salesDestination = NavDestination(
  NavSection.sales,
  'Sales',
  LucideIcons.shoppingCart,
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
const NavDestination teamDestination = NavDestination(
  NavSection.team,
  'Team',
  LucideIcons.users,
);
const NavDestination outletsDestination = NavDestination(
  NavSection.outlets,
  'Outlets',
  LucideIcons.store,
);

/// The navigation for one role.
///
/// An employee sells and reads the catalogue; running the business - people,
/// outlets, transfers - is the owner's. Both see the same reports, because money
/// visibility is the same for everyone in this tranche.
List<NavDestination> destinationsFor(BusinessRole role) => switch (role) {
  BusinessRole.owner => const <NavDestination>[
    dashboardDestination,
    salesDestination,
    inventoryDestination,
    reportsDestination,
    teamDestination,
    outletsDestination,
  ],
  BusinessRole.employee => const <NavDestination>[
    dashboardDestination,
    salesDestination,
    inventoryDestination,
    reportsDestination,
  ],
};
