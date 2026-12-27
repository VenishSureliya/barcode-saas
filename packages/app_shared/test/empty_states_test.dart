import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/stock_ledger_screen.dart';
import 'package:app_shared/src/widgets/inventory/product_form.dart';
import 'package:app_shared/src/widgets/ui/async_content.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

StockLedgerEntry _entry({
  required String id,
  required String product,
  required String outletId,
  required String outlet,
  String kind = 'purchase',
  double qty = 12,
}) => StockLedgerEntry(
  id: id,
  productName: product,
  unit: 'pc',
  outletId: outletId,
  outletName: outlet,
  kind: kind,
  qty: qty,
  createdAt: DateTime.now().subtract(const Duration(hours: 1)),
  actorName: 'Venish Sureliya',
);

Widget _ledgerApp(List<StockLedgerEntry> ledger) => ProviderScope(
  overrides: <Override>[
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(BusinessRole.owner),
    accountProvider.overrideWith(
      (Ref ref) => Stream<Account?>.value(demoAccount),
    ),
    sessionProvider.overrideWith((Ref ref) async => demoSession),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    outletComparisonProvider.overrideWith(
      (Ref ref) async => demoOutletSnapshots,
    ),
    stockLedgerProvider.overrideWith((Ref ref) async => ledger),
  ],
  child: ShadApp(theme: AppTheme.light(), home: const StockLedgerScreen()),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('an empty catalogue offers the owner a 48 px add action', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    await tester.pumpWidget(
      routedApp(AppPath.inventory, products: const <Product>[]),
    );
    await tester.pumpAndSettle();

    expect(find.text('No products yet'), findsOneWidget);
    final Finder empty = find.widgetWithText(EmptyState, 'No products yet');
    expect(empty, findsOneWidget);
    final Finder action = find.descendant(
      of: empty,
      matching: find.widgetWithText(ShadButton, 'Add product'),
    );
    expect(action, findsOneWidget);
    expect(tester.getRect(action).height, greaterThanOrEqualTo(48));

    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(find.byKey(productNameKey), findsOneWidget);
  });

  testWidgets('an empty catalogue offers an employee a propose action', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    await tester.pumpWidget(
      routedApp(
        AppPath.inventory,
        session: _employeeSession,
        products: const <Product>[],
      ),
    );
    await tester.pumpAndSettle();

    final Finder empty = find.widgetWithText(EmptyState, 'No products yet');
    expect(empty, findsOneWidget);
    final Finder action = find.descendant(
      of: empty,
      matching: find.widgetWithText(ShadButton, 'Propose product'),
    );
    expect(action, findsOneWidget);
    expect(tester.getRect(action).height, greaterThanOrEqualTo(48));

    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(find.byKey(productNameKey), findsOneWidget);
  });

  testWidgets('a search with no matches offers Clear search and resets it', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    await tester.pumpWidget(routedApp(AppPath.inventory));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches'), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsNothing);
    final Finder empty = find.widgetWithText(EmptyState, 'Nothing matches');
    final Finder clear = find.descendant(
      of: empty,
      matching: find.widgetWithText(ShadButton, 'Clear search'),
    );
    expect(clear, findsOneWidget);
    expect(tester.getRect(clear).height, greaterThanOrEqualTo(48));

    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(find.text('Nothing matches'), findsNothing);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    expect(
      tester.widget<ShadInput>(find.byType(ShadInput).first).controller?.text,
      isEmpty,
    );
  });

  testWidgets('a filtered-empty ledger offers Clear filters and restores it', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    await tester.pumpWidget(
      _ledgerApp(<StockLedgerEntry>[
        _entry(
          id: 'a',
          product: 'Arrived',
          outletId: demoOutletId,
          outlet: 'Main Road',
          qty: 9,
        ),
        _entry(
          id: 'b',
          product: 'Sold',
          outletId: demoSecondOutletId,
          outlet: 'Station Road',
          kind: 'sale',
          qty: -3,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Out'));
    await tester.pumpAndSettle();
    expect(find.text('Sold'), findsOneWidget);
    expect(find.text('Arrived'), findsNothing);

    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();
    expect(find.text('No movements match these filters'), findsOneWidget);

    final Finder empty = find.widgetWithText(
      EmptyState,
      'No movements match these filters',
    );
    final Finder clear = find.descendant(
      of: empty,
      matching: find.widgetWithText(ShadButton, 'Clear filters'),
    );
    expect(clear, findsOneWidget);
    expect(tester.getRect(clear).height, greaterThanOrEqualTo(48));

    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(find.text('No movements match these filters'), findsNothing);
    expect(find.text('Arrived'), findsOneWidget);
    expect(find.text('Sold'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChips<LedgerDirection>>(
            find.byType(ChoiceChips<LedgerDirection>),
          )
          .selected,
      LedgerDirection.both,
    );
  });
}
