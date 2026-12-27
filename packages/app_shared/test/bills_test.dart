import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/bill_screen.dart';
import 'package:app_shared/src/screens/bills_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app(Widget home, {Session? session, List<BillSummary>? bills}) =>
    signedInApp(
      ShadApp(theme: AppTheme.light(), home: home),
      session: session ?? demoSession,
      bills: bills ?? demoBillHistory,
    );

/// The same page, but reached through the app's router, so the links in it
/// open real pages instead of failing for want of a router.
Widget _routed(String at, {Session? session, List<BillSummary>? bills}) =>
    routedApp(
      at,
      session: session ?? demoSession,
      bills: bills ?? demoBillHistory,
    );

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

    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('Main Road'), findsOneWidget);
    expect(find.text('Station Road'), findsOneWidget);
    expect(find.text('₹13,000'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Last 7 days'), findsOneWidget);
  });

  testWidgets('opening a sale shows its line and the receipt action', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));

    await tester.pumpWidget(_routed(AppPath.salesHistory));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Receipt sale-000'), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.text('2 pc × ₹6,500'), findsOneWidget);
    expect(find.text('₹13,000'), findsWidgets);
    expect(find.text('Receipt'), findsOneWidget);

    // The owner sees what the sale cost and what it kept.
    expect(find.text('Cost'), findsOneWidget);
    expect(find.text('₹8,400'), findsOneWidget);
    expect(find.text('Margin'), findsOneWidget);
    expect(find.text('₹4,600'), findsOneWidget);
  });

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
  });

  testWidgets('a till discount is shown as an adjustment, not lost', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1400));

    await tester.pumpWidget(_app(const BillScreen(saleId: 'sale-0002')));
    await tester.pumpAndSettle();

    // The lines come to ₹3,000; the customer paid ₹2,750.
    expect(find.text('Adjustment'), findsOneWidget);
    expect(find.text('-₹250'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);
  });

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

    final double lineX = tester.getTopLeft(find.text('Basalt 65% Keyboard')).dx;
    expect(lineX, lessThan(60));
    expect(
      tester.getTopLeft(find.text('₹13,000').last).dx,
      closeTo(lineX, 0.5),
    );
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

    await tester.ensureVisible(find.text('Main Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(LucideIcons.printer), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
  });
}
