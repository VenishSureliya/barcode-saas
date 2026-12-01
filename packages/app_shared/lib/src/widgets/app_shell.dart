import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../screens/dashboard_screen.dart';
import '../screens/inventory_screen.dart';
import '../screens/outlets_screen.dart';
import '../screens/reports_screen.dart';
import '../screens/sales_screen.dart';
import '../screens/team_screen.dart';
import '../theme/motion.dart';
import 'shell/bottom_bar.dart';
import 'shell/nav_destination.dart';
import 'shell/sidebar.dart';
import 'shell/top_bar.dart';

/// The app frame: brand rail on desktop, top bar + bottom tabs on phones.
///
/// It owns only navigation state. Screens stay unaware of the frame, so the same
/// `DashboardScreen` renders in both layouts. The rail is rebuilt from the
/// role, which is why an employee never sees Team or Outlets.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.session, required this.member, super.key});

  final Session session;
  final Membership member;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const double _railBreakpoint = 1024;

  /// The section, not its index: switching to a business where the person is
  /// an employee drops Team and Outlets from the list, and an index would then
  /// point at a different screen.
  NavSection _section = NavSection.dashboard;

  void _select(NavSection section) {
    if (section == _section) return;
    setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessRole role = widget.member.role;
    final List<NavDestination> destinations = destinationsFor(role);
    final NavSection shown =
        destinations.any(
          (NavDestination destination) => destination.section == _section,
        )
        ? _section
        : NavSection.dashboard;

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= _railBreakpoint;
            final Widget body = _Body(section: shown, role: role);

            if (wide) {
              return Row(
                children: <Widget>[
                  Sidebar(
                    destinations: destinations,
                    selected: shown,
                    onSelect: _select,
                    session: widget.session,
                    member: widget.member,
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        TopBar(
                          session: widget.session,
                          member: widget.member,
                          onOpenApprovals: () => _select(NavSection.team),
                        ),
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: <Widget>[
                TopBar(
                  compact: true,
                  session: widget.session,
                  member: widget.member,
                  onOpenApprovals: () => _select(NavSection.team),
                ),
                Expanded(child: body),
                BottomBar(
                  destinations: destinations,
                  selected: shown,
                  onSelect: _select,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Cross-fades between destinations instead of swapping the whole page.
///
/// A fade plus 8 px of travel keeps the change noticeable without sliding the
/// body sideways on every tab tap.
class _Body extends StatelessWidget {
  const _Body({required this.section, required this.role});

  final NavSection section;
  final BusinessRole role;

  @override
  Widget build(BuildContext context) {
    final Duration duration = Motion.of(context, Motion.base);

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Motion.emphasized,
      switchOutCurve: Motion.standard,
      // A Stack's default loose fit lets a page shrink-wrap to its content, and
      // its default centre alignment then floats the shorter pages in the
      // middle of the window: the heading lands at a different height on every
      // tab, with dead space above it. Pages must own the full height and start
      // at the top, so the frame asks for exactly that.
      layoutBuilder: (Widget? current, List<Widget> previous) {
        return Stack(
          fit: StackFit.expand,
          alignment: Alignment.topCenter,
          children: <Widget>[...previous, ?current],
        );
      },
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.008),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: switch (section) {
        NavSection.dashboard => const DashboardScreen(
          key: ValueKey<NavSection>(NavSection.dashboard),
        ),
        NavSection.sales => const SalesScreen(
          key: ValueKey<NavSection>(NavSection.sales),
        ),
        NavSection.inventory => const InventoryScreen(
          key: ValueKey<NavSection>(NavSection.inventory),
        ),
        NavSection.reports => const ReportsScreen(
          key: ValueKey<NavSection>(NavSection.reports),
        ),
        NavSection.team => const TeamScreen(
          key: ValueKey<NavSection>(NavSection.team),
        ),
        NavSection.outlets => OutletsScreen(
          key: const ValueKey<NavSection>(NavSection.outlets),
          role: role,
        ),
      },
    );
  }
}
