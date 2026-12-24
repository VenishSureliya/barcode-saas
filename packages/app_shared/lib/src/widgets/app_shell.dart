import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../navigation/app_paths.dart';
import '../navigation/app_router.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import 'shell/bottom_bar.dart';
import 'shell/cart_chip.dart';
import 'shell/nav_destination.dart';
import 'shell/sidebar.dart';
import 'shell/top_bar.dart';

/// The app frame: brand rail on desktop, top bar + bottom tabs on phones.
///
/// The frame is outside the router, so it is constant. Every page — a tab, a
/// product, a bill, the import review — draws in the body beside the same rail,
/// and each has its own address (`/inventory/product/<id>`). Opening a page
/// cannot take the navigation away, because the navigation is not inside the
/// page.
///
/// The rail is rebuilt from the role, which is why an employee never sees
/// Manage (people, outlets and approvals).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    required this.session,
    required this.member,
    this.startupLocation,
    super.key,
  });

  final Session session;
  final Membership member;

  /// The address the app was opened at, for the first router only.
  ///
  /// Later rebuilds (switching business, for instance) keep the platform's
  /// default, so a change of business does not send the reader back to a link
  /// they followed an hour ago.
  final String? startupLocation;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late GoRouter _router = _build(initial: widget.startupLocation);

  GoRouter _build({String? initial}) {
    return buildAppRouter(
      session: widget.session,
      member: widget.member,
      initialLocation: initial,
      chrome: (BuildContext context, Widget child) => AppChrome(
        session: widget.session,
        member: widget.member,
        child: child,
      ),
    );
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switching business changes which tabs exist, so the routes are rebuilt
    // rather than left pointing at a screen this role may not open.
    final bool sameAccount =
        oldWidget.session.account.id == widget.session.account.id &&
        oldWidget.member.businessId == widget.member.businessId &&
        oldWidget.member.role == widget.member.role;
    if (sameAccount) return;

    final GoRouter previous = _router;
    _router = _build();
    previous.dispose();
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Router.withConfig(config: _router);
  }
}

/// The constant part of the screen: rail, top bar, phone tabs.
///
/// The selected destination is read from the address rather than held in state,
/// so a link, a refresh or the Back button keeps the rail honest.
class AppChrome extends ConsumerWidget {
  const AppChrome({
    required this.session,
    required this.member,
    required this.child,
    super.key,
  });

  static const double _railBreakpoint = 1024;

  final Session session;
  final Membership member;

  /// The current page, built by the router.
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessRole role = member.role;
    final List<NavDestination> destinations = destinationsFor(role);
    final GoRouterState state = GoRouterState.of(context);
    final NavSection? selected = AppPath.sectionOf(state.uri.path);
    final String title = AppPath.titleOf(state.uri.path);
    final bool hideCartChip = state.uri.path == AppPath.cart;
    final int approvals = ref.watch(pendingApprovalsProvider);
    // The keyboard covers the bottom of the window rather than resizing the
    // app frame. While it is open, the phone tab bar steps aside and the cart
    // strip sits directly above the keyboard so a sale stays visible while
    // searching or typing.
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bool keyboardOpen = keyboardInset > 0;

    void select(NavSection section) {
      context.go(AppPath.roots[section] ?? AppPath.dashboard);
    }

    void openCart() {
      if (state.uri.path != AppPath.cart) {
        context.go(AppPath.cart, extra: state.uri.path);
      }
    }

    void openAccount() {
      if (state.uri.path != AppPath.account) {
        context.go(AppPath.account, extra: state.uri.path);
      }
    }

    return PopScope(
      // A tab root is the top of the app; anywhere deeper, the phone's back
      // gesture goes up one page instead of leaving the app.
      canPop: AppPath.roots.containsValue(state.uri.path),
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        context.go(AppPath.backTarget(state.uri.path, state.extra));
      },
      child: ColoredBox(
        color: theme.colorScheme.background,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool wide = constraints.maxWidth >= _railBreakpoint;

              if (wide) {
                return Row(
                  children: <Widget>[
                    Sidebar(
                      destinations: destinations,
                      selected: selected,
                      onSelect: select,
                      session: session,
                      member: member,
                      manageBadge: approvals,
                      onOpenAccount: openAccount,
                    ),
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          TopBar(
                            title: title,
                            session: session,
                            onOpenCart: openCart,
                            onOpenAccount: openAccount,
                          ),
                          Expanded(
                            child: _CartOverlayFrame(
                              wide: true,
                              hideCart: hideCartChip,
                              keyboardInset: keyboardInset,
                              onOpenCart: openCart,
                              child: child,
                            ),
                          ),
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
                    title: title,
                    session: session,
                    onOpenCart: openCart,
                    onOpenAccount: openAccount,
                  ),
                  Expanded(
                    child: _CartOverlayFrame(
                      wide: false,
                      hideCart: hideCartChip,
                      keyboardInset: keyboardOpen ? keyboardInset : 0,
                      onOpenCart: openCart,
                      child: child,
                    ),
                  ),
                  if (!keyboardOpen)
                    BottomBar(
                      destinations: destinations,
                      selected: selected,
                      onSelect: select,
                      manageBadge: approvals,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Places the floating cart chip over the page body, above the bottom bar on a
/// phone and in the bottom-right corner on a desk.
class _CartOverlayFrame extends StatelessWidget {
  const _CartOverlayFrame({
    required this.wide,
    required this.hideCart,
    required this.keyboardInset,
    required this.onOpenCart,
    required this.child,
  });

  final bool wide;
  final bool hideCart;

  /// Height of the on-screen keyboard covering the bottom of the frame.
  ///
  /// On a phone the tab bar is removed while the keyboard is open, so the body
  /// reaches the bottom of the window and this inset is the complete lift
  /// needed. On desktop the frame already reaches the bottom.
  final double keyboardInset;
  final VoidCallback onOpenCart;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(child: child),
        if (!hideCart)
          Positioned(
            left: Space.md,
            right: Space.md,
            bottom: Space.md + keyboardInset,
            child: Align(
              alignment: wide ? Alignment.bottomRight : Alignment.bottomCenter,
              child: CartChip(onOpenCart: onOpenCart),
            ),
          ),
      ],
    );
  }
}
