import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/reports_screen.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app({
  Session session = demoSession,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<OutletSnapshot>? outletSnapshots,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
}) => signedInApp(
  ShadApp(theme: AppTheme.light(), home: const ReportsScreen()),
  session: session,
  deadStock: deadStock,
  movements: movements,
  outletSnapshots: outletSnapshots,
  customers: customers,
  suppliers: suppliers,
);

const Session _employeeSession = Session(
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

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('on a desk the report actions lead left and periods sit right', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 1200));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final Rect back = tester.getRect(find.widgetWithText(ShadButton, 'Money'));
    final Rect first = tester.getRect(
      find.widgetWithText(ShadButton, 'Sales history'),
    );
    final Rect last = tester.getRect(
      find.widgetWithText(ShadButton, 'Restock plan'),
    );
    final Finder period = find.byType(ChoiceChips<ReportPeriod>);
    final Rect chips = tester.getRect(period);

    // Back to Money starts at the page's left edge, followed by the actions.
    expect(back.left, closeTo(Space.huge, 1));
    expect(first.left, greaterThan(back.right));
    expect(last.right, lessThan(chips.left));

    // Period chips occupy one compact row on the right, sharing the buttons'
    // vertical centre.
    expect(chips.right, closeTo(1400 - Space.huge, 1));
    expect(chips.center.dy, closeTo(first.center.dy, 1));
    expect(chips.width, lessThan(320));
    for (final String label in <String>['Today', 'Week', 'Month']) {
      expect(find.text(label), findsOneWidget);
    }
    final Offset today = tester.getCenter(find.text('Today'));
    final Offset week = tester.getCenter(find.text('Week'));
    final Offset month = tester.getCenter(find.text('Month'));
    expect(week.dy, closeTo(today.dy, 0.5));
    expect(month.dy, closeTo(today.dy, 0.5));
    expect(today.dx, lessThan(week.dx));
    expect(week.dx, lessThan(month.dx));
  });

  testWidgets('outlet comparison scores each shop with a share and margin', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Main Road: revenue ₹12,500, 58% of total revenue, gross margin '
        '₹5,000, 40% of revenue, 8 sales, 14 items sold, stock value ₹2,700, '
        '2 below reorder',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Station Road: revenue ₹9,000, 42% of total revenue, gross margin '
        '₹4,000, 44% of revenue, 5 sales, 7 items sold, stock value ₹8,100, '
        '1 below reorder',
      ),
      findsOneWidget,
    );
    expect(find.text('58% of total revenue'), findsOneWidget);
    expect(find.text('42% of total revenue'), findsOneWidget);
    expect(find.text('40% of revenue'), findsOneWidget);
    expect(find.text('44% of revenue'), findsOneWidget);
    expect(find.text('restock needed'), findsAtLeastNWidgets(2));
    semantics.dispose();
  });

  testWidgets('a quiet outlet with no sales is laid out, not left empty', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 1400));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        outletSnapshots: const <OutletSnapshot>[
          OutletSnapshot(
            outletId: 'o1',
            name: 'Test',
            revenuePaise: 0,
            saleCount: 0,
            itemsSold: 0,
            cogsPaise: 0,
            stockValuePaise: 0,
            lowStockCount: 0,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Test: revenue ₹0, no revenue in this period, gross margin ₹0, '
        'nothing sold yet, 0 sales, 0 items sold, stock value ₹0, nothing '
        'below reorder',
      ),
      findsOneWidget,
    );
    expect(find.text('No revenue in this period'), findsOneWidget);
    expect(find.text('nothing sold yet'), findsWidgets);
    expect(find.text('nothing to reorder'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('outlet comparison survives 200 % text on the smallest phone', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(320, 1600));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Outlet comparison'), findsOneWidget);
    expect(find.textContaining('Main Road'), findsWidgets);
    expect(find.textContaining('Station Road'), findsWidgets);
  });

  testWidgets('the shelves are priced at cost, at list and by category', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('What the shelves are worth'), findsOneWidget);
    expect(find.text('At cost'), findsOneWidget);
    // Twelve lamps at ₹900 cost the business ₹10,800 and would bring in
    // ₹18,000 at list. The same cost figure appears again in dead stock, so
    // the panel is checked by its own row labels and the list figure.
    expect(find.text('₹10,800'), findsWidgets);
    expect(find.text('At list'), findsOneWidget);
    expect(find.text('₹18,000'), findsWidgets);
    expect(find.text('Margin in stock'), findsOneWidget);
    expect(find.text('₹7,200'), findsOneWidget);

    // The keyboard has never been stocked, so only the lamp's category is
    // worth anything, and it is the whole shelf.
    expect(find.text('Lighting'), findsOneWidget);
    expect(find.text('100% of stock'), findsOneWidget);
  });

  testWidgets('dead stock names the article, the quantity and the money', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Dead stock'), findsOneWidget);
    expect(find.textContaining('tied up in one product'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsWidgets);
    expect(find.textContaining('12 pc on hand'), findsOneWidget);
    expect(find.textContaining('last sold'), findsOneWidget);
    expect(find.text('₹10,800'), findsWidgets);
    expect(find.text('30 days'), findsOneWidget);
  });

  testWidgets(
    'a wider window re-reads the same stock with a calm empty state',
    (WidgetTester tester) async {
      _sized(tester, const Size(1400, 1600));

      await tester.pumpWidget(_app(deadStock: const <DeadStockItem>[]));
      await tester.pumpAndSettle();

      expect(
        find.text('Nothing with stock has gone 30 days without a sale.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('90 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('90 days'));
      await tester.pumpAndSettle();

      expect(
        find.text('Nothing with stock has gone 90 days without a sale.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Every product with stock has sold inside this'),
        findsOneWidget,
      );
    },
  );

  testWidgets('movements are four columns on a desk', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 1800));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('What moved'), findsOneWidget);
    expect(find.text('In'), findsOneWidget);
    expect(find.text('Out'), findsOneWidget);
    expect(find.text('Sold'), findsOneWidget);
    expect(find.text('Damaged'), findsOneWidget);
    expect(find.text('Main Road'), findsWidgets);
    expect(find.text('Station Road'), findsWidgets);
  });

  testWidgets('a phone at 200 % text stacks the movements instead', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('What moved'), findsOneWidget);
    expect(find.textContaining('Damaged'), findsWidgets);
    expect(find.text('What the shelves are worth'), findsOneWidget);
    expect(find.text('Dead stock'), findsOneWidget);
  });

  testWidgets('reports offers a way back to Money and a money owed bridge', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(customers: demoCustomers, suppliers: demoSuppliers),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ShadButton, 'Money'), findsOneWidget);
    expect(find.widgetWithText(ShadButton, 'Finance'), findsNothing);
    expect(find.text('Money owed'), findsOneWidget);
    expect(find.text('Customers owe you'), findsOneWidget);
    expect(find.text('₹750'), findsOneWidget);
    expect(find.text('You owe suppliers'), findsOneWidget);
    expect(find.text('₹2,500'), findsOneWidget);
    expect(find.text('Open Money'), findsOneWidget);
    expect(find.text('Open customers'), findsOneWidget);
    expect(find.text('Open suppliers'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^Customers owe you, ₹750, ')),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('₹750'), matching: find.byType(FittedBox)),
      findsNothing,
    );
    // The original six-tile comparison is untouched.
    expect(find.text('Revenue'), findsWidgets);
    expect(find.text('Gross margin'), findsWidgets);
    expect(find.text('Items sold'), findsWidgets);
    expect(find.text('Stock value'), findsWidgets);
    expect(find.text('Outlet comparison'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('money owed links open the matching Money section', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    await tester.pumpWidget(
      routedApp(
        AppPath.reports,
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Open customers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open customers'));
    await tester.pumpAndSettle();
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);

    await tester.pumpWidget(
      routedApp(
        AppPath.reports,
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Open suppliers'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open suppliers'));
    await tester.pumpAndSettle();
    expect(find.text('Meridian Wholesale'), findsOneWidget);
    expect(find.text('You owe Meridian Wholesale ₹2,500'), findsOneWidget);
  });

  testWidgets('money owed shows dashes while loading, never zero', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    final Completer<List<Customer>> customers = Completer<List<Customer>>();
    final Completer<List<SupplierBalance>> suppliers =
        Completer<List<SupplierBalance>>();
    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            customersProvider.overrideWith((Ref ref) => customers.future),
            supplierBalancesProvider.overrideWith(
              (Ref ref) => suppliers.future,
            ),
          ],
          child: ShadApp(theme: AppTheme.light(), home: const ReportsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Money owed'), findsOneWidget);
    expect(find.text('Customers owe you'), findsOneWidget);
    expect(find.text('You owe suppliers'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('₹0'), findsNothing);
    expect(find.text('All khatas are clear'), findsNothing);
    expect(find.text('Open Money'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('employees do not get dead-end Money links on Reports', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    await tester.pumpWidget(
      _app(
        session: _employeeSession,
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ShadButton, 'Finance'), findsNothing);
    expect(find.text('Money owed'), findsNothing);
    expect(find.text('Open Money'), findsNothing);
    expect(find.text('Customers owe you'), findsNothing);
    expect(find.text('You owe suppliers'), findsNothing);
    expect(find.text('What the shelves are worth'), findsOneWidget);
    // Back still returns to Money, where the employee's own tabs live.
    expect(find.widgetWithText(ShadButton, 'Money'), findsOneWidget);
  });

  testWidgets('reports copy has no mojibake separators', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1400, 2400));
    await tester.pumpWidget(_app(customers: demoCustomers));
    await tester.pumpAndSettle();

    final Iterable<String> copy = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text text) => text.data ?? '')
        .where((String text) => text.isNotEmpty);
    expect(copy.any((String text) => text.contains('Â')), isFalse);
    expect(copy.any((String text) => text.contains('Ã')), isFalse);
    expect(copy.any((String text) => text.contains(' · ')), isTrue);
  });
}
