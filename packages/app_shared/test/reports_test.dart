import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/reports_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app({
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
}) => signedInApp(
  ShadApp(theme: AppTheme.light(), home: const ReportsScreen()),
  deadStock: deadStock,
  movements: movements,
);

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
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
}
