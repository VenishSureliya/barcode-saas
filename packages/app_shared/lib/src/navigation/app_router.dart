import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/account_screen.dart';
import '../auth/session.dart';
import '../feedback.dart';
import '../screens/bill_screen.dart';
import '../screens/bills_screen.dart';
import '../screens/cart_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/finance/customer_khata_page.dart';
import '../screens/finance/expense_form_page.dart';
import '../screens/finance/finance_screen.dart';
import '../screens/import_screen.dart';
import '../screens/inventory_screen.dart';
import '../screens/labels_screen.dart';
import '../screens/manage_screen.dart';
import '../screens/prices_screen.dart';
import '../screens/reports_screen.dart';
import '../screens/restock_screen.dart';
import '../screens/stock_ledger_screen.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/inventory/product_detail_page.dart';
import '../widgets/inventory/product_form.dart';
import '../widgets/inventory/stock_movement_form.dart';
import '../widgets/shell/nav_destination.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/leave_guard.dart';
import '../widgets/ui/page_scaffold.dart';
import 'app_paths.dart';

/// What the router wraps every page in: the rail, the top bar, the phone tabs.
///
/// The frame is passed in rather than imported, so the router knows nothing
/// about how the app looks and the shell knows nothing about routes.
typedef AppChromeBuilder = Widget Function(BuildContext context, Widget child);

/// The route table for the signed-in business.
///
/// Every page is a route, so the frame never moves: opening a product, a bill
/// or the import review draws inside the body, beside the same rail. It also
/// means the address changes with the page — a refresh, a shared link and the
/// browser's Back all land on the page they name.
///
/// Pages are reached with `go`, not `push`: an imperative push keeps the base
/// address in the browser (go_router reports the base location and keeps the
/// pushed page only in the history state), which would give every page the URL
/// of the tab it was opened from. Going to the page's own address is what makes
/// the address true, and [AppPath.parentOf] gives Back its answer.
GoRouter buildAppRouter({
  required Session session,
  required Membership member,
  required AppChromeBuilder chrome,
  String? initialLocation,
}) {
  final Set<NavSection> allowed = <NavSection>{
    for (final NavDestination destination in destinationsFor(member.role))
      destination.section,
  };

  return GoRouter(
    // No `initialLocation` in the app: go_router already prefers the address
    // the platform opened, which is how a pasted link or a refresh lands on the
    // same page. Tests pass one because the platform reports `/`.
    initialLocation: initialLocation,
    debugLogDiagnostics: false,
    redirect: (BuildContext context, GoRouterState state) {
      final String path = state.uri.path;
      // Old bookmarks follow the pages that replaced them.
      if (path == '/sales' || path == '/sales/cart') return AppPath.cart;
      if (path == '/team' || path == '/outlets') return AppPath.manage;
      // Reports is a Money section now; a bookmarked tab query still lands on
      // the same Reports page.
      if (path == AppPath.finance &&
          state.uri.queryParameters['tab'] == 'reports') {
        return AppPath.reports;
      }
      // Employees record their own expenses; customer khatas and supplier
      // bills are an owner's view, so a pasted link lands on My expenses.
      if (path.startsWith('${AppPath.finance}/udhaar/') &&
          member.role != BusinessRole.owner) {
        return AppPath.finance;
      }
      // Owner-only Money tabs are not a dead end for an employee: a pasted
      // link lands on the employee's Money root (My expenses and Reports).
      final String? tab = state.uri.queryParameters['tab'];
      if (path == AppPath.finance &&
          member.role != BusinessRole.owner &&
          tab != null &&
          const <String>{
            'overview',
            'udhaar',
            'customers',
            'khata',
            'payables',
            'to-pay',
            'to_pay',
            'suppliers',
          }.contains(tab.toLowerCase())) {
        return AppPath.finance;
      }
      final NavSection? section = AppPath.sectionOf(path);
      if (section != null && !allowed.contains(section)) {
        return AppPath.dashboard;
      }
      return null;
    },
    routes: <RouteBase>[
      ShellRoute(
        builder: (BuildContext context, GoRouterState state, Widget child) =>
            chrome(context, child),
        routes: <RouteBase>[
          GoRoute(path: '/', redirect: _toDashboard),
          GoRoute(
            path: AppPath.dashboard,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _tabPage(state, const DashboardScreen()),
          ),
          GoRoute(
            path: AppPath.cart,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _page(state, const CartScreen()),
          ),
          GoRoute(
            path: AppPath.account,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _page(state, const AccountScreen()),
          ),
          GoRoute(
            path: AppPath.salesHistory,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _page(state, const BillsScreen()),
          ),
          GoRoute(
            path: '/sales/bill/:saleId',
            pageBuilder: (BuildContext context, GoRouterState state) => _page(
              state,
              BillScreen(
                saleId: state.pathParameters['saleId']!,
                backLabel: _billBackLabel(state.extra),
              ),
            ),
          ),
          GoRoute(
            path: AppPath.inventory,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _tabPage(state, const InventoryScreen()),
            routes: <RouteBase>[
              GoRoute(
                path: 'new',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const ProductFormPage()),
              ),
              GoRoute(
                path: 'import',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const ImportScreen()),
              ),
              GoRoute(
                path: 'labels',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const LabelsScreen()),
              ),
              GoRoute(
                path: 'prices',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const PricesScreen()),
              ),
              GoRoute(
                path: 'ledger',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const StockLedgerScreen()),
              ),
              // Last, so `new`, `import`, `labels`, `prices` and `ledger` win
              // over the product pattern instead of being read as an id.
              GoRoute(
                path: 'product/:productId',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(
                      state,
                      _ProductRoute(
                        productId: state.pathParameters['productId']!,
                        backLabel: state.extra == AppPath.cart
                            ? 'Cart'
                            : state.extra == AppPath.dashboard
                            ? 'Dashboard'
                            : 'Inventory',
                      ),
                    ),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'edit',
                    pageBuilder: (BuildContext context, GoRouterState state) =>
                        _page(
                          state,
                          _ProductEditRoute(
                            productId: state.pathParameters['productId']!,
                          ),
                        ),
                  ),
                  GoRoute(
                    path: 'stock',
                    pageBuilder: (BuildContext context, GoRouterState state) =>
                        _page(
                          state,
                          _ProductStockRoute(
                            productId: state.pathParameters['productId']!,
                          ),
                        ),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: AppPath.restock,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _page(state, const RestockScreen()),
          ),
          GoRoute(
            path: AppPath.reports,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _tabPage(state, const ReportsScreen()),
          ),
          GoRoute(
            path: AppPath.finance,
            pageBuilder: (BuildContext context, GoRouterState state) => _page(
              state,
              FinanceScreen(
                initialTab: state.uri.queryParameters['tab'],
                opener: state.extra is String ? state.extra as String : null,
              ),
            ),
            routes: <RouteBase>[
              GoRoute(
                path: 'expenses/new',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(state, const ExpenseFormPage()),
              ),
              GoRoute(
                path: 'udhaar/:customerId',
                pageBuilder: (BuildContext context, GoRouterState state) =>
                    _page(
                      state,
                      CustomerKhataPage(
                        customerId: state.pathParameters['customerId']!,
                      ),
                    ),
              ),
            ],
          ),
          GoRoute(
            path: AppPath.manage,
            pageBuilder: (BuildContext context, GoRouterState state) =>
                _tabPage(state, ManageScreen(role: member.role)),
          ),
          // A link to something that no longer exists lands on the dashboard
          // rather than on an error page outside the frame.
          GoRoute(path: '/:rest(.*)', redirect: _toDashboard),
        ],
      ),
    ],
  );
}

String _toDashboard(BuildContext context, GoRouterState state) =>
    AppPath.dashboard;

/// The name of the page a bill's Back control returns to.
///
/// A bill can be opened from the cart, the dashboard, reports, Money or the
/// sales history. The opener passes its address as `extra`; this turns that
/// address into the word printed on Back, falling back to Sales history after
/// a refresh or a shared link.
String _billBackLabel(Object? extra) {
  if (extra is! String) return 'Sales history';
  final int query = extra.indexOf('?');
  final String path = query < 0 ? extra : extra.substring(0, query);
  if (path == AppPath.cart) return 'Cart';
  if (path == AppPath.dashboard || path == AppPath.restock) return 'Dashboard';
  if (path == AppPath.reports) return 'Reports';
  if (path == AppPath.salesHistory) return 'Sales history';
  if (path.startsWith('${AppPath.finance}/udhaar/')) return 'Khata';
  if (path == AppPath.finance || path.startsWith('${AppPath.finance}/')) {
    return 'Money';
  }
  if (path.startsWith('${AppPath.inventory}/product/')) return 'Product';
  if (path == AppPath.inventory || path.startsWith('${AppPath.inventory}/')) {
    return 'Inventory';
  }
  return 'Sales history';
}

/// A tab: the body hands over through the paper, exactly as it did when the
/// frame swapped the page itself.
Page<void> _tabPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.base,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          return appPageTransition(
            context,
            animation,
            secondaryAnimation,
            child,
            curve: Motion.emphasized,
            travel: 0.008,
          );
        },
  );
}

/// A page inside a tab: the app's own push transition, unchanged.
///
/// The system back gesture is handled here as well as by the shell because a
/// nested page can carry an opener hint (a product opened from dashboard
/// search returns to the dashboard, not to Inventory). Registering the scope
/// on the page route keeps that hint with the page it belongs to.
Page<void> _page(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: _BackScope(path: state.uri.path, extra: state.extra, child: child),
    transitionDuration: Motion.base,
    reverseTransitionDuration: Motion.base,
    transitionsBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          return appPageTransition(
            context,
            animation,
            secondaryAnimation,
            child,
          );
        },
  );
}

class _BackScope extends StatelessWidget {
  const _BackScope({
    required this.path,
    required this.extra,
    required this.child,
  });

  final String path;
  final Object? extra;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RouteLeaveGuard(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, Object? result) async {
          if (didPop) return;
          if (!await LeaveGuard.confirm()) return;
          if (!context.mounted) return;
          context.go(AppPath.backTarget(path, extra));
        },
        child: child,
      ),
    );
  }
}

/// Resolves the product in the address.
///
/// The id is the address, not the object, so a refresh or a shared link opens
/// the same page. The catalogue is already in memory when a row is clicked;
/// a cold link waits for it.
class _ProductRoute extends StatelessWidget {
  const _ProductRoute({required this.productId, required this.backLabel});

  final String productId;
  final String backLabel;

  @override
  Widget build(BuildContext context) => _ResolvedProduct(
    productId: productId,
    builder: (Product product) =>
        ProductDetailPage(product: product, backLabel: backLabel),
  );
}

/// Resolves the product being edited, on the same terms.
class _ProductEditRoute extends StatelessWidget {
  const _ProductEditRoute({required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context) => _ResolvedProduct(
    productId: productId,
    builder: (Product product) => ProductFormPage(product: product),
  );
}

/// Resolves the product whose stock is being changed, on the same terms.
class _ProductStockRoute extends StatelessWidget {
  const _ProductStockRoute({required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context) => _ResolvedProduct(
    productId: productId,
    builder: (Product product) => StockMovementPage(product: product),
  );
}

/// A page that needs a product object, given only its id.
///
/// Three states, and the missing one is a real page rather than a crash: a
/// stale link is something a shop will produce.
class _ResolvedProduct extends ConsumerWidget {
  const _ResolvedProduct({required this.productId, required this.builder});

  final String productId;
  final Widget Function(Product) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(productsProvider)
        .when(
          loading: () => const _LoadingPage(label: 'Loading the product'),
          error: (Object error, StackTrace stack) => _MissingPage(
            title: 'That product could not be read',
            detail: readFailureMessage(error),
          ),
          data: (List<Product> all) {
            for (final Product product in all) {
              if (product.id == productId) return builder(product);
            }
            return const _MissingPage(
              title: 'That product is not in the catalogue',
              detail:
                  'It may have been removed. The inventory page lists what is '
                  'there now.',
            );
          },
        );
  }
}

class _LoadingPage extends StatelessWidget {
  const _LoadingPage({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return PageScaffold(
      leading: const AppBackButton(),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xl),
          child: Text('$label…', style: theme.muted),
        ),
      ],
    );
  }
}

class _MissingPage extends StatelessWidget {
  const _MissingPage({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      children: <Widget>[
        EmptyState(title: title, body: detail, icon: LucideIcons.searchX),
      ],
    );
  }
}
