import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/dashboard_screen.dart';
import 'package:app_shared/src/screens/finance/finance_screen.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/inventory/product_form.dart';
import 'package:app_shared/src/widgets/shell/sidebar.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The app's real router inside the app's real frame, so a test can see both
/// what the address became and whether the navigation is still on screen.
///
/// The router is returned rather than hidden: the address is the thing under
/// test, and `currentConfiguration.uri` is the address the browser is on.
({GoRouter router, Widget app}) _shell({
  String at = AppPath.dashboard,
  Session session = demoSession,
}) {
  final Membership member = session.memberships.first;
  final GoRouter router = buildAppRouter(
    session: session,
    member: member,
    initialLocation: at,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: session, member: member, child: child),
  );

  return (
    router: router,
    app: signedInApp(
      ShadApp.router(theme: AppTheme.light(), routerConfig: router),
      session: session,
    ),
  );
}

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// The opacity of the route transition around [screen], ignoring the page's
/// own reveal so the check is about the handover between two routes.
double _routeOpacity(WidgetTester tester, Finder screen) {
  final Finder opacities = find.ancestor(
    of: screen,
    matching: find.byType(Opacity, skipOffstage: false),
  );
  return tester.widgetList<Opacity>(opacities).first.opacity;
}

Future<void> _expectNoOverlap(
  WidgetTester tester,
  Finder leaving,
  Finder arriving,
) async {
  for (int i = 0; i <= 10; i++) {
    final double out = leaving.evaluate().isEmpty
        ? 0
        : _routeOpacity(tester, leaving);
    final double into = arriving.evaluate().isEmpty
        ? 0
        : _routeOpacity(tester, arriving);
    expect(
      out == 0 || into == 0,
      isTrue,
      reason: 'both pages visible at step $i: out=$out in=$into',
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Every address the engine was told about, which is what the browser shows.
List<String> _addresses(WidgetTester tester) {
  final List<String> reported = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.navigation,
    (MethodCall call) async {
      final Object? arguments = call.arguments;
      if (call.method == 'routeInformationUpdated' &&
          arguments is Map<Object?, Object?>) {
        reported.add('${arguments['uri']}');
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      null,
    ),
  );
  return reported;
}

const Session _employee = Session(
  account: demoAccount,
  fullName: 'Asha Patel',
  memberships: <Membership>[
    Membership(
      businessId: demoBusinessId,
      businessName: 'Sureliya Traders',
      role: BusinessRole.employee,
    ),
  ],
);

void main() {
  testWidgets('a tab opens at its own address', (WidgetTester tester) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      '/dashboard',
    );

    await tester.tap(find.text('Inventory').last);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.inventory,
    );
  });

  testWidgets('switching tabs never shows both pages at once', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final ({GoRouter router, Widget app}) shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsOneWidget);
    await tester.tap(find.text('Inventory').last);
    await tester.pump();

    await _expectNoOverlap(
      tester,
      find.byType(DashboardScreen),
      find.byType(InventoryScreen),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DashboardScreen), findsNothing);
    expect(find.byType(InventoryScreen), findsOneWidget);
  });

  testWidgets('opening a page inside a tab never shows both pages at once', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: AppPath.inventory);
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pump();

    await _expectNoOverlap(
      tester,
      find.byType(InventoryScreen),
      find.byType(ProductFormPage),
    );
    await tester.pumpAndSettle();

    expect(find.byType(InventoryScreen), findsNothing);
    expect(find.byType(ProductFormPage), findsOneWidget);
  });

  testWidgets('opening a page inside a tab keeps the rail', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: AppPath.inventory);
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(find.text('Workspace'), findsOneWidget);

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    // The page is the form, not a dialog...
    expect(find.text('Add a product'), findsOneWidget);
    // ...and the frame is still there, which is the whole point: the page
    // draws in the body, beside the same rail.
    expect(find.text('Workspace'), findsOneWidget);
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.newProduct,
    );
  });

  testWidgets('a deep link opens the page it names', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(
      at: AppPath.product('p2'),
    );
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(find.text('Solstice Desk Lamp'), findsWidgets);
    expect(find.text('Workspace'), findsOneWidget);
  });

  testWidgets('the browser is told the address of every page', (
    WidgetTester tester,
  ) async {
    // A page is only an address if the engine is told about it, so the
    // navigation channel is what this asserts on rather than the router.
    final List<String> reported = _addresses(tester);

    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: AppPath.inventory);
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    expect(reported, contains(AppPath.newProduct));
  });

  testWidgets('back goes up to the page that opened this one', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(
      at: AppPath.product('p2'),
    );
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(LucideIcons.pencil));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.editProduct('p2'),
    );

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    // The form sits under the product, so leaving it returns to the product
    // rather than to the catalogue.
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.product('p2'),
    );
  });

  testWidgets('a bill opened from the history goes back to the history', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: AppPath.reports);
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sales history').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Main Road').first);
    await tester.pumpAndSettle();

    final String billPath =
        shell.router.routerDelegate.currentConfiguration.uri.path;
    expect(billPath, startsWith('/sales/bill/'));

    await tester.tap(find.text('Sales history'));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.salesHistory,
    );
  });

  testWidgets('a link opened cold starts on the page it names', (
    WidgetTester tester,
  ) async {
    // The signed-out shell mounts a Navigator of its own, which reports `/`;
    // the address has to survive that, so the engine's view is the assertion.
    final List<String> reported = _addresses(tester);
    _wide(tester);

    await tester.pumpWidget(
      signedInApp(
        ShadApp(
          theme: AppTheme.light(),
          home: AppShell(
            session: demoSession,
            member: demoMember,
            // What the browser was opened at, read before the first frame.
            startupLocation: AppPath.product('p2'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(reported.last, AppPath.product('p2'));
    // And the frame is around it, which is the other half of the promise.
    expect(find.text('Workspace'), findsOneWidget);
  });

  testWidgets('a link to nothing lands on the dashboard', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: '/no-such-page');
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );
    expect(find.text('Total sales'), findsOneWidget);
  });

  testWidgets('an employee cannot reach Manage by typing its address', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(
      at: AppPath.manage,
      session: _employee,
    );
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );
  });

  testWidgets('old sales, team and outlet links land on their replacements', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    for (final (String from, String to) in <(String, String)>[
      ('/sales', AppPath.cart),
      ('/sales/cart', AppPath.cart),
      ('/team', AppPath.manage),
      ('/outlets', AppPath.manage),
      ('/finance?tab=reports', AppPath.reports),
    ]) {
      final ({GoRouter router, Widget app}) shell = _shell(at: from);
      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();
      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        to,
        reason: from,
      );
    }
  });

  testWidgets(
    'the Money tab opens the Money root and stays active on Reports',
    (WidgetTester tester) async {
      _wide(tester);
      final ({GoRouter router, Widget app}) shell = _shell();
      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(of: find.byType(Sidebar), matching: find.text('Money')),
      );
      await tester.pumpAndSettle();
      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.finance,
      );
      expect(find.text('Money home'), findsOneWidget);

      shell.router.go(AppPath.reports);
      await tester.pumpAndSettle();
      expect(AppPath.sectionOf(AppPath.reports), NavSection.reports);
      expect(find.text('Outlet comparison'), findsOneWidget);
    },
  );

  test('a page belongs to the tab it was opened from', () {
    expect(AppPath.sectionOf(AppPath.inventory), NavSection.inventory);
    expect(AppPath.sectionOf(AppPath.product('p2')), NavSection.inventory);
    expect(AppPath.sectionOf(AppPath.editProduct('p2')), NavSection.inventory);
    expect(AppPath.sectionOf(AppPath.manage), NavSection.manage);
    expect(AppPath.sectionOf(AppPath.reports), NavSection.reports);
    expect(AppPath.sectionOf(AppPath.finance), NavSection.reports);
    expect(AppPath.sectionOf(AppPath.restock), NavSection.dashboard);
    // Cart, Account, history and bills are frame-control pages, not tabs.
    expect(AppPath.sectionOf(AppPath.cart), isNull);
    expect(AppPath.sectionOf(AppPath.account), isNull);
    expect(AppPath.sectionOf(AppPath.bill('s1')), isNull);
    expect(AppPath.sectionOf(AppPath.salesHistory), isNull);
    // A sibling path is not the tab: `/inventory-report` is not Inventory.
    expect(AppPath.sectionOf('/inventory-report'), isNull);
  });

  test('back goes up one address, unless the opener says otherwise', () {
    expect(AppPath.parentOf(AppPath.newProduct), AppPath.inventory);
    expect(AppPath.parentOf(AppPath.labels), AppPath.inventory);
    expect(AppPath.parentOf(AppPath.product('p2')), AppPath.inventory);
    expect(AppPath.parentOf(AppPath.editProduct('p2')), AppPath.product('p2'));
    expect(AppPath.parentOf(AppPath.productStock('p2')), AppPath.product('p2'));
    expect(AppPath.parentOf(AppPath.bill('s1')), AppPath.salesHistory);
    expect(AppPath.parentOf(AppPath.cart), AppPath.dashboard);
    expect(AppPath.parentOf(AppPath.account), AppPath.dashboard);
    expect(AppPath.parentOf(AppPath.manage), AppPath.dashboard);
    expect(AppPath.parentOf(AppPath.salesHistory), AppPath.reports);
    expect(AppPath.parentOf(AppPath.restock), AppPath.dashboard);
    expect(AppPath.parentOf(AppPath.inventory), AppPath.dashboard);

    // The cart opened the bill, so back returns there rather than to a history
    // the cashier never saw.
    expect(AppPath.backTarget(AppPath.bill('s1'), AppPath.cart), AppPath.cart);
    // A refresh drops the hint, and the address alone still has an answer.
    expect(AppPath.backTarget(AppPath.bill('s1'), null), AppPath.salesHistory);
    // A hint has to be an address, not whatever was in `extra`.
    expect(AppPath.backTarget(AppPath.newProduct, 42), AppPath.inventory);
  });

  test('every page names itself in the bar', () {
    // A tab says its own name.
    expect(AppPath.titleOf(AppPath.dashboard), 'Dashboard');
    expect(AppPath.titleOf(AppPath.inventory), 'Inventory');
    expect(AppPath.titleOf(AppPath.reports), 'Reports');
    expect(AppPath.titleOf(AppPath.manage), 'Manage');

    // A page inside a tab says the kind of page it is; the record it shows is
    // printed on the page itself.
    expect(AppPath.titleOf(AppPath.product('p2')), 'Product');
    expect(AppPath.titleOf(AppPath.editProduct('p2')), 'Edit product');
    expect(AppPath.titleOf(AppPath.productStock('p2')), 'Stock');
    expect(AppPath.titleOf(AppPath.bill('s1')), 'Bill');
    expect(AppPath.titleOf(AppPath.cart), 'Cart');
    expect(AppPath.titleOf(AppPath.account), 'Account');
    expect(AppPath.titleOf(AppPath.salesHistory), 'Sales history');
    expect(AppPath.titleOf(AppPath.newProduct), 'Add a product');

    // Money is the top-level destination, with its own nested pages and
    // Reports as a sibling page under it.
    expect(AppPath.titleOf(AppPath.finance), 'Money');
    expect(AppPath.titleOf(AppPath.financeTab('udhaar')), 'Money');
    expect(AppPath.titleOf(AppPath.reports), 'Reports');
    expect(AppPath.titleOf(AppPath.newExpense), 'Add expense');
    expect(AppPath.titleOf(AppPath.customerKhata('c1')), 'Khata');

    // An address nobody planned for still says something true.
    expect(AppPath.titleOf('/no-such-page'), 'GStock');
  });

  test('Money and its pages stay under the Money tab', () {
    expect(AppPath.sectionOf(AppPath.finance), NavSection.reports);
    expect(AppPath.sectionOf(AppPath.financeTab('udhaar')), NavSection.reports);
    expect(AppPath.sectionOf(AppPath.newExpense), NavSection.reports);
    expect(AppPath.sectionOf(AppPath.customerKhata('c1')), NavSection.reports);
    expect(AppPath.roots[NavSection.reports], AppPath.finance);

    expect(AppPath.parentOf(AppPath.finance), AppPath.dashboard);
    expect(AppPath.parentOf(AppPath.reports), AppPath.finance);
    expect(
      AppPath.parentOf(AppPath.newExpense),
      AppPath.financeTab('expenses'),
    );
    expect(
      AppPath.parentOf(AppPath.customerKhata('c1')),
      AppPath.financeTab('udhaar'),
    );
    expect(
      AppPath.backTarget(AppPath.newExpense, AppPath.financeTab('expenses')),
      AppPath.financeTab('expenses'),
    );
  });

  testWidgets('Money opens Reports and Back returns to Money', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(at: AppPath.finance);
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(ChoiceChips<FinanceTab>),
        matching: find.text('Reports'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.reports,
    );
    expect(find.text('Outlet comparison'), findsOneWidget);
    expect(find.text('Money home'), findsNothing);

    await tester.tap(find.widgetWithText(ShadButton, 'Money'));
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.finance,
    );
    expect(find.text('Money home'), findsOneWidget);
  });

  testWidgets(
    'a finance deep link selects its section and back goes to the list',
    (WidgetTester tester) async {
      _wide(tester);
      final ({GoRouter router, Widget app}) udhaar = _shell(
        at: AppPath.financeTab('udhaar'),
      );
      await tester.pumpWidget(udhaar.app);
      await tester.pumpAndSettle();
      expect(
        udhaar.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.finance,
      );
      expect(
        find.text('No customers yet — add your first customer'),
        findsOneWidget,
      );

      final ({GoRouter router, Widget app}) form = _shell(
        at: AppPath.newExpense,
      );
      await tester.pumpWidget(form.app);
      await tester.pumpAndSettle();
      expect(
        find.text('Bought stock to sell? Use Add stock instead.'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(ShadButton, 'Expenses'));
      await tester.pumpAndSettle();
      expect(
        form.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.finance,
      );
      expect(
        form
            .router
            .routerDelegate
            .currentConfiguration
            .uri
            .queryParameters['tab'],
        'expenses',
      );
      expect(find.text('Add expense'), findsOneWidget);
    },
  );

  testWidgets('an employee finance deep link lands on My expenses only', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell(
      at: AppPath.financeTab('udhaar'),
      session: _employee,
    );
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.finance,
    );
    expect(find.text('My expenses'), findsWidgets);
    expect(find.text('Overview'), findsNothing);
    expect(find.text('Customers'), findsNothing);
    expect(find.text('Suppliers'), findsNothing);
    expect(find.text('Udhaar'), findsNothing);
    expect(find.text('Reports'), findsOneWidget);

    // Reports is still reachable for an employee from their Money tabs.
    await tester.tap(
      find.descendant(
        of: find.byType(ChoiceChips<FinanceTab>),
        matching: find.text('Reports'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.reports,
    );
    expect(find.text('Outlet comparison'), findsOneWidget);
    expect(find.text('Money owed'), findsNothing);

    final ({GoRouter router, Widget app}) khata = _shell(
      at: AppPath.customerKhata('c-0001'),
      session: _employee,
    );
    await tester.pumpWidget(khata.app);
    await tester.pumpAndSettle();
    expect(
      khata.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.finance,
    );
    expect(find.text('Udhaar khata'), findsNothing);
  });

  testWidgets('a bill Back label follows the page that opened it', (
    WidgetTester tester,
  ) async {
    _wide(tester);
    final ({GoRouter router, Widget app}) shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    for (final (Object? opener, String label) in <(Object?, String)>[
      (AppPath.cart, 'Cart'),
      (AppPath.dashboard, 'Dashboard'),
      (AppPath.reports, 'Reports'),
      (AppPath.financeTab('udhaar'), 'Money'),
      (AppPath.financeTab('payables'), 'Money'),
      (AppPath.finance, 'Money'),
      (AppPath.customerKhata('c-0001'), 'Khata'),
      (AppPath.inventory, 'Inventory'),
      (AppPath.product('p2'), 'Product'),
      (AppPath.salesHistory, 'Sales history'),
      ('/no-such-page', 'Sales history'),
      (null, 'Sales history'),
    ]) {
      shell.router.go(AppPath.bill('sale-0001'), extra: opener);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(ShadButton, label),
        findsOneWidget,
        reason: 'opener $opener',
      );
    }
  });
}
