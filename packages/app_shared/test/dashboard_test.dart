import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/sales_activity_feed.dart';
import 'package:app_shared/src/widgets/dashboard/sales_chart.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the dashboard shows only the four overview sections', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.text('Total sales'), findsOneWidget);
    expect(find.text('Current stock value'), findsOneWidget);
    expect(find.text('Revenue'), findsOneWidget);
    expect(find.text('Sales activity'), findsOneWidget);

    // The old operational panels moved to their own pages.
    expect(find.text('Needs restocking'), findsNothing);
    expect(find.text('Outlets this month'), findsNothing);
    expect(find.text('Recent activity'), findsNothing);
    expect(find.textContaining('waiting for an owner'), findsNothing);

    handle.dispose();
  });

  testWidgets(
    'the dashboard sections sit directly on the paper, not in cards',
    (WidgetTester tester) async {
      _phone(tester);
      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      for (final String label in <String>[
        'Total sales',
        'Current stock value',
        'Revenue',
        'Sales activity',
      ]) {
        expect(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(AppSurface),
          ),
          findsNothing,
          reason: '$label should not be wrapped in a card',
        );
      }
    },
  );

  testWidgets('total sales leads with the big figure and switches period', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Total sales today, ₹12,500, 8 sales, 14 items sold',
      ),
      findsOneWidget,
    );
    expect(find.text('₹48,500'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Total sales period, Today'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Week period'));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Total sales this week, ₹48,500, 38 sales, 74 items sold',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Total sales period, Week'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Total sales period, Week'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Month period'));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Total sales this month, ₹1,50,000, 96 sales, 184 items sold',
      ),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('the revenue chart filters between day, week and month', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Revenue for month'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Revenue for month')).value,
      contains('Total ₹1,50,000'),
    );

    final Finder tabs = find.byType(ChoiceChips<ReportPeriod>);
    await tester.tap(find.descendant(of: tabs, matching: find.text('Week')));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Revenue for week'), findsOneWidget);
    expect(find.textContaining('₹48,500 · 38 sales'), findsOneWidget);

    await tester.tap(find.descendant(of: tabs, matching: find.text('Today')));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Revenue for today'), findsOneWidget);
    expect(find.textContaining('₹12,500 · 8 sales'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('a cancelled sale is logged in sales activity', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        RegExp(
          '^Venish Sureliya cancelled the sale of Solstice Desk Lamp at '
          'Station Road, ',
        ),
      ),
      findsOneWidget,
    );
    expect(find.text('Cancelled'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('a sales activity row names the seller and opens the bill', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      routedApp(AppPath.dashboard, dashboard: demoDashboard),
    );
    await tester.pumpAndSettle();

    final Finder row = find.bySemanticsLabel(
      RegExp('^Asha Patel sold Basalt 65% Keyboard at Main Road, '),
    );
    expect(row, findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(
          '^Venish Sureliya sold Solstice Desk Lamp to Rohan Mehta at '
          'Station Road, ',
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('011226001'), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('sales activity rows lead with product, status and amount', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Finder feed = find.byType(SalesActivityFeed);
    expect(
      find.descendant(of: feed, matching: find.text('Asha Patel')),
      findsNothing,
    );
    expect(
      find.descendant(of: feed, matching: find.text('Venish Sureliya')),
      findsNothing,
    );
    expect(
      find.descendant(of: feed, matching: find.text('AP')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: feed, matching: find.text('VS')),
      findsNWidgets(2),
    );

    expect(find.text('Sold item'), findsOneWidget);
    expect(find.text('Sold item to Rohan Mehta'), findsOneWidget);
    expect(find.text('Cancelled sale'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
    expect(find.text('Bill 301126001'), findsNWidgets(2));
    expect(find.text('1 Dec, 09:30'), findsOneWidget);
    expect(find.text('Station Road'), findsNWidgets(2));
    expect(
      find.descendant(
        of: feed,
        matching: find.byIcon(LucideIcons.chevronRight),
      ),
      findsNothing,
    );

    final Text amount = tester.widget<Text>(find.text('₹13,000'));
    expect(amount.style!.fontSize, 18);

    // Row hover surfaces keep a real gap between them.
    final Finder rows = find.descendant(
      of: feed,
      matching: find.byType(AppPressable),
    );
    final Rect first = tester.getRect(rows.at(0));
    final Rect second = tester.getRect(rows.at(1));
    expect(second.top - first.bottom, greaterThanOrEqualTo(Space.sm));

    handle.dispose();
  });

  testWidgets('an employee sees only their own sales in the activity feed', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      signedInApp(
        _app(),
        dashboard: demoEmployeeDashboard,
        session: const Session(
          account: demoAccount,
          fullName: 'Asha Patel',
          memberships: <Membership>[
            Membership(
              businessId: demoBusinessId,
              businessName: 'Sureliya Traders',
              role: BusinessRole.employee,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sales activity'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('^Asha Patel sold Basalt 65% Keyboard at Main Road, '),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Venish Sureliya sold Solstice Desk Lamp'),
      findsNothing,
    );

    handle.dispose();
  });

  testWidgets(
    'the dashboard uses the width beside the rail on a wide monitor',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      final Rect sales = tester.getRect(find.text('Total sales'));
      final Rect stock = tester.getRect(find.text('Current stock value'));
      // 1920 minus the 258 px rail and two 48 px gutters leaves about 1566 px,
      // split between the two top sections; the old 1280 px cap threw away the
      // right side of the monitor.
      expect(stock.left, greaterThan(sales.left + 500));
      expect(stock.top, closeTo(sales.top, 12));
      final Rect chart = tester.getRect(
        find.bySemanticsLabel(RegExp('Revenue for month')),
      );
      expect(chart.width, greaterThan(650));
    },
  );

  testWidgets('the numeric stats are centred in their sections', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Rect hero = tester.getRect(
      find.bySemanticsLabel(RegExp('^Total sales today, ')),
    );
    expect(
      tester.getCenter(find.text('₹12,500')).dx,
      closeTo(hero.center.dx, 1),
    );

    final Rect stock = tester.getRect(
      find.bySemanticsLabel(RegExp('^Current stock value, ')),
    );
    expect(
      tester.getCenter(find.text('₹10,800')).dx,
      closeTo(stock.center.dx, 1),
    );

    // The small titles are centred over the numbers on a phone, and the old
    // stock icon box is gone.
    expect(
      tester.getCenter(find.text('Total sales')).dx,
      closeTo(hero.center.dx, 1),
    );
    expect(
      tester.getCenter(find.text('Current stock value')).dx,
      closeTo(stock.center.dx, 1),
    );
    expect(find.byIcon(LucideIcons.packageCheck), findsNothing);

    handle.dispose();
  });

  testWidgets('revenue puts its total on the title row to the right', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Rect revenue = tester.getRect(find.text('Revenue'));
    final Rect total = tester.getRect(
      find.textContaining('₹1,50,000 · 96 sales'),
    );
    expect(total.top, lessThan(revenue.bottom));
    expect(total.center.dy, closeTo(revenue.center.dy, 12));
    expect(total.left, greaterThan(revenue.right));
    expect(total.right, closeTo(390 - 20, 1));
  });

  testWidgets('the period dropdown has balanced text and arrow margins', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Finder trigger = find.bySemanticsLabel('Total sales period, Today');
    final AnimatedContainer pill = tester.widget<AnimatedContainer>(
      find.descendant(of: trigger, matching: find.byType(AnimatedContainer)),
    );
    final EdgeInsets padding = pill.padding! as EdgeInsets;
    expect(padding.left, Space.md);
    expect(padding.right, Space.sm);
    expect(padding.right, lessThan(padding.left));
    expect(tester.getSize(trigger).height, AppTheme.controlHeight);

    handle.dispose();
  });

  testWidgets('on a wide screen the numeric stats align to the left', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Rect hero = tester.getRect(
      find.bySemanticsLabel(RegExp('^Total sales today, ')),
    );
    expect(tester.getTopLeft(find.text('₹12,500')).dx, closeTo(hero.left, 1));

    final Rect stock = tester.getRect(
      find.bySemanticsLabel(RegExp('^Current stock value, ')),
    );
    expect(tester.getTopLeft(find.text('₹10,800')).dx, closeTo(stock.left, 1));

    handle.dispose();
  });

  testWidgets('the revenue tooltip appears only while hovering the chart', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    const ValueKey<String> tooltip = ValueKey<String>('sales-chart-tooltip');
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.byKey(tooltip), findsNothing);

    final Rect plot = tester.getRect(find.byType(TrendLine));
    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await mouse.addPointer(location: const Offset(1, 1));
    await tester.pump();

    await mouse.moveTo(plot.center);
    await tester.pumpAndSettle();
    expect(find.byKey(tooltip), findsOneWidget);

    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(find.byKey(tooltip), findsNothing);

    await mouse.removePointer();
  });

  testWidgets('tapping the chart shows its tooltip until tapping outside', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    const ValueKey<String> tooltip = ValueKey<String>('sales-chart-tooltip');
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Rect plot = tester.getRect(find.byType(TrendLine));
    expect(find.byKey(tooltip), findsNothing);

    await tester.tapAt(plot.center);
    await tester.pumpAndSettle();
    expect(find.byKey(tooltip), findsOneWidget);

    await tester.tap(find.text('Total sales'));
    await tester.pumpAndSettle();
    expect(find.byKey(tooltip), findsNothing);
  });

  testWidgets('the hero and stock cards are announced in one sentence', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp('^Total sales today, ')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Current stock value, ')),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('total sales carries quiet udhaar and supplier links', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      signedInApp(_app(), customers: demoCustomers, suppliers: demoSuppliers),
    );
    await tester.pumpAndSettle();

    // Still the four modules; the lines live inside Total sales.
    expect(find.text('Total sales'), findsOneWidget);
    expect(find.text('Current stock value'), findsOneWidget);
    expect(find.text('Revenue'), findsOneWidget);
    expect(find.text('Sales activity'), findsOneWidget);
    expect(find.text('Customers owe you ₹750'), findsOneWidget);
    expect(find.text('You owe suppliers ₹2,500'), findsOneWidget);
    expect(find.text('Open'), findsNWidgets(2));

    // Neither link is tucked inside a new card.
    expect(
      find.ancestor(
        of: find.text('Open').first,
        matching: find.byType(AppSurface),
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      routedApp(
        AppPath.dashboard,
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();
    final Finder openCustomers = find.bySemanticsLabel(
      RegExp(r'^Open customers and udhaar, Customers owe you '),
    );
    expect(openCustomers, findsOneWidget);
    await tester.ensureVisible(openCustomers);
    await tester.pumpAndSettle();
    await tester.tap(openCustomers);
    await tester.pumpAndSettle();
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);

    await tester.pumpWidget(
      routedApp(
        AppPath.dashboard,
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();
    final Finder openSuppliers = find.bySemanticsLabel(
      RegExp(r'^Open suppliers to pay, You owe suppliers '),
    );
    expect(openSuppliers, findsOneWidget);
    await tester.ensureVisible(openSuppliers);
    await tester.pumpAndSettle();
    await tester.tap(openSuppliers);
    await tester.pumpAndSettle();
    expect(find.text('Meridian Wholesale'), findsOneWidget);
  });

  testWidgets('employees see no dead-end udhaar or supplier links', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      signedInApp(
        _app(),
        dashboard: demoEmployeeDashboard,
        session: const Session(
          account: demoAccount,
          fullName: 'Asha Patel',
          memberships: <Membership>[
            Membership(
              businessId: demoBusinessId,
              businessName: 'Sureliya Traders',
              role: BusinessRole.employee,
            ),
          ],
        ),
        customers: demoCustomers,
        suppliers: demoSuppliers,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Customers owe you'), findsNothing);
    expect(find.textContaining('You owe suppliers'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'^Open (customers|suppliers)')),
      findsNothing,
    );
  });

  testWidgets('dashboard hides finance lines while loading or failed', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final Completer<List<Customer>> pending = Completer<List<Customer>>();
    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            customersProvider.overrideWith((Ref ref) => pending.future),
            supplierBalancesProvider.overrideWith(
              (Ref ref) async => throw StateError('internal secret'),
            ),
          ],
          child: _app(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Total sales'), findsOneWidget);
    expect(find.textContaining('Customers owe you'), findsNothing);
    expect(find.textContaining('You owe suppliers'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(r'^Open (customers|suppliers)')),
      findsNothing,
    );
    expect(find.textContaining('internal secret'), findsNothing);
    expect(find.text('₹0'), findsNothing);
  });
}
