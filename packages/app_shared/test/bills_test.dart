import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/receipts/receipt_pdf.dart';
import 'package:app_shared/src/screens/bill_screen.dart';
import 'package:app_shared/src/screens/bills_screen.dart';
import 'package:app_shared/src/widgets/inventory/scanner_launcher.dart';
import 'package:app_shared/src/widgets/ui/page_action.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app(
  Widget home, {
  Session? session,
  List<BillSummary>? bills,
  TenancyRepository? repository,
  DemoStore? store,
}) => signedInApp(
  ShadApp(theme: AppTheme.light(), home: home),
  session: session ?? demoSession,
  bills: bills ?? demoBillHistory,
  repository: repository,
  store: store,
);

/// The same page, but reached through the app's router, so the links in it
/// open real pages instead of failing for want of a router.
Widget _routed(
  String at, {
  Session? session,
  List<BillSummary>? bills,
  TenancyRepository? repository,
  DemoStore? store,
}) => routedApp(
  at,
  session: session ?? demoSession,
  bills: bills ?? demoBillHistory,
  repository: repository,
  store: store,
);

({GoRouter router, Widget app}) _shellAt(String at, {DemoStore? store}) {
  final DemoStore repository = store ?? DemoStore();
  final GoRouter router = buildAppRouter(
    session: demoSession,
    member: demoMember,
    initialLocation: at,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: demoSession, member: demoMember, child: child),
  );
  return (
    router: router,
    app: signedInApp(
      ShadApp.router(theme: AppTheme.light(), routerConfig: router),
      repository: repository,
      store: repository,
    ),
  );
}

const Session _employeeSession = Session(
  account: demoAccount,
  fullName: 'Asha Patel',
  memberships: <Membership>[
    Membership(
      businessId: demoBusinessId,
      businessName: 'Kavach Traders',
      role: BusinessRole.employee,
    ),
  ],
);

class _SlowCancelStore extends DemoStore {
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> cancelSale(String saleId) async {
    await gate.future;
    await super.cancelSale(saleId);
  }
}

class _FailingLookupStore extends DemoStore {
  @override
  Future<String?> saleIdByBillNumber({
    required String businessId,
    required String billNo,
  }) async {
    throw const TenancyFailure(
      'Cannot reach the server. Check your connection and try again.',
    );
  }
}

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the history lists every visible sale, newest first', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));

    await tester.pumpWidget(_app(const BillsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Find a bill'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('011226001'), findsOneWidget);
    expect(find.text('301126001'), findsOneWidget);
    expect(find.text('Main Road'), findsOneWidget);
    expect(find.text('Station Road'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
    expect(find.text('₹13,000'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('Scan or enter bill number'), findsOneWidget);
  });

  testWidgets(
    'history rows name bill, customer, status and amount for readers',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));
      final SemanticsHandle handle = tester.ensureSemantics();

      await tester.pumpWidget(_app(const BillsScreen()));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Bill 011226001, Paid, ₹13,000, .*Main Road, 2 items · Cash$',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Bill 301126001, Rohan Mehta, Partially paid, ₹750 due, '
            r'₹2,750, .*Station Road, 2 items · UPI$',
          ),
        ),
        findsOneWidget,
      );
      handle.dispose();
    },
  );

  testWidgets(
    'opening a sale shows its bill number, status, customer, lines, payment and barcode',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));

      await tester.pumpWidget(_routed(AppPath.salesHistory));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Main Road'));
      await tester.pumpAndSettle();

      expect(find.text('011226001'), findsOneWidget);
      expect(find.text('Paid'), findsNWidgets(2));
      expect(find.text('Walk-in'), findsOneWidget);
      expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
      expect(find.text('2 pc × ₹6,500'), findsOneWidget);
      expect(find.text('₹13,000'), findsWidgets);
      expect(find.text('Items'), findsOneWidget);
      expect(find.text('Payment'), findsOneWidget);
      expect(find.text('Share receipt'), findsOneWidget);
      expect(find.text('New sale'), findsOneWidget);
      expect(find.text('Cancel sale'), findsOneWidget);
      expect(find.text('GSB011226001'), findsOneWidget);
      expect(
        find.text(
          'Bill 011226001 · Scan this code with GStock to open this bill.',
        ),
        findsOneWidget,
      );
      expect(find.text('Copy bill number'), findsOneWidget);
      expect(find.textContaining('A reprint uses'), findsNothing);

      // The owner sees what the sale cost and what it kept, in its own panel.
      expect(find.text('Profit'), findsOneWidget);
      expect(find.text('Cost'), findsOneWidget);
      expect(find.text('₹8,400'), findsOneWidget);
      expect(find.text('Margin'), findsOneWidget);
      expect(find.text('₹4,600'), findsOneWidget);
    },
  );

  testWidgets('an employee sees the bill but not its cost or margin', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));

    await tester.pumpWidget(
      _app(const BillScreen(saleId: 'sale-0001'), session: _employeeSession),
    );
    await tester.pumpAndSettle();

    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.text('₹13,000'), findsWidgets);
    expect(find.text('Cost'), findsNothing);
    expect(find.text('Margin'), findsNothing);
    expect(find.text('Profit'), findsNothing);
  });

  testWidgets(
    'a partially paid bill shows customer, subtotal, discount, paid, due and method',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));

      await tester.pumpWidget(_app(const BillScreen(saleId: 'sale-0002')));
      await tester.pumpAndSettle();

      expect(find.text('301126001'), findsOneWidget);
      expect(find.text('Partially paid'), findsOneWidget);
      expect(find.text('Rohan Mehta'), findsOneWidget);
      // The lines come to ₹3,000; the customer paid ₹2,750, of which ₹750 is due.
      expect(find.text('Subtotal'), findsOneWidget);
      expect(find.text('₹3,000'), findsNWidgets(2));
      expect(find.text('Discount'), findsOneWidget);
      expect(find.text('-₹250'), findsOneWidget);
      expect(find.text('₹2,750'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('₹2,000'), findsOneWidget);
      expect(find.text('Due'), findsOneWidget);
      expect(find.text('₹750'), findsOneWidget);
      expect(find.text('Method'), findsOneWidget);
      expect(find.text('UPI'), findsOneWidget);
    },
  );

  testWidgets(
    'a pending credit bill shows Pending, customer, zero paid and due',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      final String customerId = await store.createCustomer(
        businessId: demoBusinessId,
        name: 'Test Customer',
        phone: '9999999999',
      );
      final String saleId = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[
          SaleLineDraft(productId: 'p2', qty: 1, unitPricePaise: 150000),
        ],
        paymentMethod: 'credit',
        customerId: customerId,
        amountPaidPaise: 0,
      );

      await tester.pumpWidget(
        _app(
          BillScreen(saleId: saleId),
          repository: store,
          store: store,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('281226001'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Test Customer'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(find.text('₹0'), findsOneWidget);
      expect(find.text('Due'), findsOneWidget);
      expect(find.text('₹1,500'), findsWidgets);
      expect(find.text('Method'), findsOneWidget);
      expect(find.text('Udhaar'), findsOneWidget);
      expect(find.text('credit'), findsNothing);
    },
  );

  testWidgets(
    'a credit bill with a payment hides Cancel sale and explains why',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      final String customerId = await store.createCustomer(
        businessId: demoBusinessId,
        name: 'Ramesh Kumar',
      );
      final String saleId = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[
          SaleLineDraft(productId: 'p2', qty: 1, unitPricePaise: 150000),
        ],
        paymentMethod: 'credit',
        customerId: customerId,
        amountPaidPaise: 50000,
      );

      await tester.pumpWidget(
        _app(
          BillScreen(saleId: saleId),
          repository: store,
          store: store,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cancel sale'), findsNothing);
      expect(
        find.text(
          'This bill has a payment recorded. Refund or adjust the payment '
          'before cancelling.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('New sale opens the cart and Back returns to the bill', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));
    final ({GoRouter router, Widget app}) shell = _shellAt(
      AppPath.bill('sale-0001'),
    );

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('New sale'));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.text('Selling from'), findsOneWidget);
    expect(find.text('Basket'), findsOneWidget);

    // The bill was left as the opener hint, so the system back gesture and
    // the route's back handling return to it instead of the dashboard.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.bill('sale-0001'),
    );
    expect(find.text('011226001'), findsOneWidget);
  });

  testWidgets(
    'Share receipt shows Preparing receipt… while the share is in flight',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));
      final DemoStore store = DemoStore();
      final Completer<void> gate = Completer<void>();
      Future<void> slowShare({
        required Bill bill,
        required ReceiptHeader header,
      }) => gate.future;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [receiptSharerProvider.overrideWithValue(slowShare)],
          child: _routed(
            AppPath.bill('sale-0001'),
            repository: store,
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Share receipt'));
      await tester.pump();

      expect(find.text('Preparing receipt…'), findsOneWidget);
      expect(find.text('Share receipt'), findsNothing);
      expect(
        tester
            .widget<PageAction>(
              find.ancestor(
                of: find.text('Preparing receipt…'),
                matching: find.byType(PageAction),
              ),
            )
            .enabled,
        isFalse,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Share receipt'), findsOneWidget);
    },
  );

  testWidgets('Reports opens the full sales history', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 3000));

    await tester.pumpWidget(_routed(AppPath.reports));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sales history'));
    await tester.pumpAndSettle();

    // The history page is open: its period chips and its list are here.
    expect(find.text('Last 7 days'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
  });

  testWidgets('cancelling a sale restores its stock and marks the bill', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));
    final DemoStore store = DemoStore();
    double stockAtMain() => store.stockList
        .firstWhere(
          (StockLevel level) =>
              level.productId == 'p1' && level.outletId == demoOutletId,
        )
        .qty;
    final double before = stockAtMain();

    await tester.pumpWidget(
      routedApp(AppPath.bill('sale-0001'), store: store, repository: store),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cancel sale'), findsOneWidget);
    await tester.tap(find.text('Cancel sale'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this sale?'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Cancel sale'),
      ),
    );
    await tester.pumpAndSettle();

    // The bill is now marked cancelled and offers no second cancellation.
    expect(find.text('Cancel sale'), findsNothing);
    expect(find.text('New sale'), findsNothing);
    expect(find.text('Share receipt'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect((await store.bill('sale-0001')).cancelled, isTrue);

    // Both keyboards on the bill are back on the shelf.
    expect(stockAtMain(), before + 2);
    expect(
      store.ledgerList.any(
        (StockLedgerEntry entry) =>
            entry.productName == 'Basalt 65% Keyboard' &&
            entry.kind == 'return' &&
            entry.qty == 2 &&
            entry.note == 'Sale cancelled',
      ),
      isTrue,
    );
  });

  testWidgets('cancelling a sale shows a statement, not a question', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));
    final _SlowCancelStore store = _SlowCancelStore();

    await tester.pumpWidget(
      routedApp(AppPath.bill('sale-0001'), store: store, repository: store),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancel sale'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Cancel sale'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cancelling…'), findsOneWidget);
    expect(find.text('Cancelling?'), findsNothing);

    store.gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('an empty window says so instead of drawing a blank card', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));

    await tester.pumpWidget(
      _app(const BillsScreen(), bills: const <BillSummary>[]),
    );
    await tester.pumpAndSettle();

    expect(find.text('No sales in this window'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('Find a bill'), findsOneWidget);
  });

  testWidgets('a narrow row starts at the panel edge, not in the middle', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));

    await tester.pumpWidget(_routed(AppPath.salesHistory));
    await tester.pumpAndSettle();

    // The row used to shrink to its content and centre inside the card, which
    // left a phone-sized bill floating in the middle of the panel.
    final double nameX = tester.getTopLeft(find.text('Main Road')).dx;
    expect(nameX, lessThan(60));
    expect(tester.getTopLeft(find.text('₹13,000')).dx, closeTo(nameX, 0.5));

    await tester.ensureVisible(find.text('Main Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();

    final Finder line = find.text('Basalt 65% Keyboard');
    final double lineX = tester.getTopLeft(line).dx;
    expect(lineX, lessThan(60));
    final Finder itemsPanel = find.ancestor(
      of: line,
      matching: find.byType(AppPanel),
    );
    final Finder lineAmount = find
        .descendant(of: itemsPanel, matching: find.text('₹13,000'))
        .first;
    expect(tester.getTopLeft(lineAmount).dx, closeTo(lineX, 0.5));
  });

  testWidgets('a phone at 200 % text keeps the history and bill readable', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 900),
          textScaler: TextScaler.linear(2),
        ),
        child: _routed(AppPath.salesHistory),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final RenderParagraph reference = tester.renderObject<RenderParagraph>(
      find.text('301126001'),
    );
    expect(reference.didExceedMaxLines, isFalse);
    final RenderParagraph customer = tester.renderObject<RenderParagraph>(
      find.text('Rohan Mehta'),
    );
    expect(customer.didExceedMaxLines, isFalse);

    await tester.ensureVisible(find.text('Main Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(LucideIcons.share2), findsOneWidget);
    final RenderParagraph lineName = tester.renderObject<RenderParagraph>(
      find.text('Basalt 65% Keyboard'),
    );
    expect(lineName.didExceedMaxLines, isFalse);
    expect(find.text('011226001'), findsOneWidget);
  });

  testWidgets('typing a bill number or GSB code opens the matching bill', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));
    final DemoStore store = DemoStore();

    await tester.pumpWidget(
      _routed(AppPath.salesHistory, repository: store, store: store),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, '011-226-001');
    await tester.tap(find.text('Open bill'));
    await tester.pumpAndSettle();

    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.text('011226001'), findsOneWidget);

    await tester.pumpWidget(
      _routed(AppPath.salesHistory, repository: store, store: store),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, 'gsb 301-126-001');
    await tester.tap(find.text('Open bill'));
    await tester.pumpAndSettle();

    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.text('301126001'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsOneWidget);
  });

  testWidgets(
    'the bill lookup explains invalid, missing and network errors inline',
    (WidgetTester tester) async {
      _sized(tester, const Size(1100, 1400));
      final SemanticsHandle handle = tester.ensureSemantics();

      final DemoStore store = DemoStore();
      await tester.pumpWidget(
        _routed(AppPath.salesHistory, repository: store, store: store),
      );
      await tester.pumpAndSettle();

      const String invalid =
          'Enter a bill number like 261226001, or scan the bill barcode.';
      await tester.enterText(find.byType(ShadInput).first, 'not a bill');
      await tester.tap(find.text('Open bill'));
      await tester.pumpAndSettle();
      expect(find.text(invalid), findsOneWidget);
      expect(find.bySemanticsLabel(invalid), findsOneWidget);
      expect(find.byType(BillScreen), findsNothing);

      const String missing = 'No bill found for 999999999 in this business.';
      await tester.enterText(find.byType(ShadInput).first, '999-999-999');
      await tester.tap(find.text('Open bill'));
      await tester.pumpAndSettle();
      expect(find.text(missing), findsOneWidget);
      expect(find.bySemanticsLabel(missing), findsOneWidget);
      expect(find.byType(BillScreen), findsNothing);

      final _FailingLookupStore failing = _FailingLookupStore();
      await tester.pumpWidget(
        _routed(AppPath.salesHistory, repository: failing, store: failing),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(ShadInput).first, '011226001');
      await tester.tap(find.text('Open bill'));
      await tester.pumpAndSettle();
      const String network =
          'Cannot reach the server. Check your connection and try again.';
      expect(find.text(network), findsOneWidget);
      expect(find.bySemanticsLabel(network), findsOneWidget);
      expect(find.byType(BillScreen), findsNothing);
      handle.dispose();
    },
  );

  testWidgets('the bill lookup scan button uses the camera scanner', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));
    final DemoStore store = DemoStore();
    Future<String?> fakeScanner(BuildContext context) async => 'GSB011226001';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [barcodeScannerProvider.overrideWithValue(fakeScanner)],
        child: _routed(AppPath.salesHistory, repository: store, store: store),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scan barcode'));
    await tester.pumpAndSettle();

    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.text('011226001'), findsOneWidget);
  });
}
