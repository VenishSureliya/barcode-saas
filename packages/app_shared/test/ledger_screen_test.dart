import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/stock_ledger_screen.dart';
import 'package:app_shared/src/widgets/inventory/stock_ledger_list.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

StockLedgerEntry _entry({
  String id = 'l1',
  String product = 'Solstice Desk Lamp',
  String outletId = demoOutletId,
  String outlet = 'Main Road',
  String kind = 'purchase',
  double qty = 12,
  DateTime? at,
  String? actor = 'Venish Sureliya',
}) => StockLedgerEntry(
  id: id,
  productName: product,
  unit: 'pc',
  outletId: outletId,
  outletName: outlet,
  kind: kind,
  qty: qty,
  createdAt: at ?? DateTime.now().subtract(const Duration(hours: 1)),
  actorName: actor,
);

List<Override> _overrides(List<StockLedgerEntry> ledger) => <Override>[
  businessIdProvider.overrideWithValue(demoBusinessId),
  roleProvider.overrideWithValue(BusinessRole.owner),
  accountProvider.overrideWith(
    (Ref ref) => Stream<Account?>.value(demoAccount),
  ),
  sessionProvider.overrideWith((Ref ref) async => demoSession),
  outletsProvider.overrideWith((Ref ref) async => demoOutlets),
  outletComparisonProvider.overrideWith((Ref ref) async => demoOutletSnapshots),
  stockLedgerProvider.overrideWith((Ref ref) async => ledger),
];

Widget _app(
  List<StockLedgerEntry> ledger, {
  Widget home = const StockLedgerScreen(),
}) => ProviderScope(
  overrides: _overrides(ledger),
  child: ShadApp(theme: AppTheme.light(), home: home),
);

/// The same data, reached through the app's router, so a link inside the page
/// opens the real destination.
Widget _routed(List<StockLedgerEntry> ledger, String at) => ProviderScope(
  overrides: _overrides(ledger),
  child: ShadApp.router(
    theme: AppTheme.light(),
    routerConfig: buildAppRouter(
      session: demoSession,
      member: demoSession.memberships.first,
      initialLocation: at,
      chrome: (BuildContext context, Widget child) => child,
    ),
  ),
);

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a ledger reads as days, with a count and a signed row', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));

    // Anchored to noon so the grouping never depends on the hour the suite
    // happens to run; only the calendar day is under test.
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day, 12);
    final DateTime yesterday = today.subtract(const Duration(days: 1));

    await tester.pumpWidget(
      _app(<StockLedgerEntry>[
        _entry(id: 'a', at: today),
        _entry(
          id: 'b',
          kind: 'sale',
          qty: -2,
          at: today.add(const Duration(hours: 1)),
        ),
        _entry(id: 'c', qty: 5, at: yesterday),
      ]),
    );
    await tester.pumpAndSettle();

    // Two calendar days, so two headings and one row under the older one.
    // "Today" is also one of the period chips, so the heading is found inside
    // the day group rather than anywhere on the page.
    expect(
      find.descendant(
        of: find.byType(LedgerDayGroup),
        matching: find.text('Today'),
      ),
      findsOneWidget,
    );
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsNWidgets(3));

    // The signed quantity is what the reader checks against the count.
    expect(find.text('+12 pc'), findsOneWidget);
    expect(find.text('+5 pc'), findsOneWidget);
    expect(find.text('−2 pc'), findsOneWidget);

    // The day's own total sits in its heading.
    expect(find.text('+12 in · 2 out'), findsOneWidget);
    expect(find.text('+5 in · 0 out'), findsOneWidget);
  });

  testWidgets('the Out filter keeps only what left the shelf', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));

    await tester.pumpWidget(
      _app(<StockLedgerEntry>[
        _entry(id: 'a', product: 'Arrived', qty: 9),
        _entry(id: 'b', product: 'Sold', kind: 'sale', qty: -3),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Out'));
    await tester.pumpAndSettle();

    expect(find.text('Sold'), findsOneWidget);
    expect(find.text('Arrived'), findsNothing);

    await tester.tap(find.text('In'));
    await tester.pumpAndSettle();

    expect(find.text('Arrived'), findsOneWidget);
    expect(find.text('Sold'), findsNothing);
  });

  testWidgets('an outlet filter appears only when two outlets moved', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));

    await tester.pumpWidget(
      _app(<StockLedgerEntry>[
        _entry(id: 'a', product: 'Lamp', outlet: 'Main Road'),
        _entry(
          id: 'b',
          product: 'Keyboard',
          outletId: demoSecondOutletId,
          outlet: 'Station Road',
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Station Road'));
    await tester.pumpAndSettle();

    expect(find.text('Keyboard'), findsOneWidget);
    expect(find.text('Lamp'), findsNothing);
  });

  testWidgets('a colleague keeps their name private behind a dash', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));

    await tester.pumpWidget(
      _app(<StockLedgerEntry>[_entry(actor: null, kind: 'sale', qty: -1)]),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('· —'), findsOneWidget);
  });

  testWidgets('an empty window says so instead of showing nothing', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));

    await tester.pumpWidget(_app(const <StockLedgerEntry>[]));
    await tester.pumpAndSettle();

    expect(find.textContaining('Nothing moved in last 7 days'), findsOneWidget);
  });

  testWidgets('a phone at 200 % text keeps the ledger readable', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));
    final DateTime now = DateTime.now();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 900),
          textScaler: TextScaler.linear(2),
        ),
        child: _app(<StockLedgerEntry>[
          _entry(at: DateTime(now.year, now.month, now.day, 12)),
          _entry(
            id: 'b',
            product: 'Basalt 65% Keyboard',
            kind: 'sale',
            qty: -2,
            at: DateTime(now.year, now.month, now.day, 13),
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('+12 pc'), findsOneWidget);
  });

  testWidgets('Reports opens the ledger', (WidgetTester tester) async {
    _sized(tester, const Size(1000, 1600));

    await tester.pumpWidget(_routed(demoLedger, AppPath.reports));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stock ledger'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Every change to stock'), findsOneWidget);
    // The demo ledger is dated 1 December 2026, so its heading is a date.
    expect(find.text('Tue 1 Dec'), findsOneWidget);
    expect(find.text('Mon 30 Nov'), findsOneWidget);
  });
}
