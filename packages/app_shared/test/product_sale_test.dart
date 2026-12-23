import 'package:app_shared/src/widgets/inventory/product_sale_control.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _productPage({String at = '/inventory/product/p2'}) => routedApp(at);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder get _sale => find.byType(ProductSaleControl);

Finder _addButton() => find.descendant(
  of: _sale,
  matching: find.widgetWithText(ShadButton, 'Add to cart'),
);

void main() {
  testWidgets('a product can be added to the basket and stepped up and down', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_productPage());
    await tester.pumpAndSettle();

    expect(_addButton(), findsOneWidget);
    expect(
      find.descendant(
        of: _sale,
        matching: find.textContaining('3 pc at Main Road'),
      ),
      findsOneWidget,
    );

    await tester.tap(_addButton());
    await tester.pumpAndSettle();

    expect(_addButton(), findsNothing);
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _sale, matching: find.byType(ShadTooltip)),
      findsNothing,
      reason: 'the quantity controls do not pop a tooltip',
    );

    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 in basket'), findsNothing);
    expect(_addButton(), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('the plus button stops at the outlet shelf count', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_productPage());
    await tester.pumpAndSettle();

    await tester.tap(_addButton());
    await tester.pumpAndSettle();
    final Finder plus = find.bySemanticsLabel(
      'Increase quantity of Solstice Desk Lamp',
    );
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('3 in basket'), findsOneWidget);
    // The visual button is smaller, but its tap target stays 48 x 48.
    final Rect target = tester.getRect(plus);
    expect(target.width, greaterThanOrEqualTo(48));
    expect(target.height, greaterThanOrEqualTo(48));

    // At the shelf ceiling the plus does nothing.
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 in basket'), findsOneWidget);
    expect(find.textContaining('3 pc at Main Road'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('a product with none at this outlet cannot be added', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(_productPage(at: '/inventory/product/p1'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: _sale,
        matching: find.textContaining('None at this outlet'),
      ),
      findsOneWidget,
    );
    final ShadButton add = tester.widget<ShadButton>(_addButton());
    expect(add.enabled, isFalse);
    expect(add.onPressed, isNull);
  });

  testWidgets('the product sale control survives 200 % text on a phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_productPage());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_addButton(), findsOneWidget);
  });
}
