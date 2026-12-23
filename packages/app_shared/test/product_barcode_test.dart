import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/product_barcode.dart';
import 'package:app_shared/src/widgets/inventory/product_detail_page.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Product _product({String? barcode}) => Product(
  id: 'p-barcode',
  businessId: demoBusinessId,
  name: 'Solstice Desk Lamp',
  barcode: barcode,
  unit: 'pc',
  costPaise: 90000,
  pricePaise: 150000,
  reorderPoint: 5,
  active: true,
);

Widget _app(Product product) => ShadApp(
  theme: AppTheme.light(),
  home: ProductDetailPage(product: product),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the product page ends with its scannable barcode', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(390, 1600));
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      signedInApp(_app(_product(barcode: '8901234567891'))),
    );
    await tester.pumpAndSettle();

    final Finder barcode = find.byType(ProductBarcode);
    expect(barcode, findsOneWidget);
    expect(
      find.descendant(of: barcode, matching: find.byType(CustomPaint)),
      findsWidgets,
    );
    expect(find.bySemanticsLabel('Barcode 8901234567891'), findsOneWidget);
    expect(find.text('8901234567891'), findsWidgets);

    // It sits after the stock history section, at the very end of the page.
    final Rect history = tester.getRect(find.text('Stock history'));
    expect(tester.getRect(barcode).top, greaterThan(history.bottom));
    semantics.dispose();
  });

  testWidgets('a product without a printable barcode has no bottom strip', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(390, 1600));
    await tester.pumpWidget(signedInApp(_app(_product())));
    await tester.pumpAndSettle();

    expect(find.byType(ProductBarcode), findsNothing);
  });

  testWidgets('the barcode strip survives 200 % text on a phone', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(320, 1600));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      signedInApp(_app(_product(barcode: '8901234567891'))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ProductBarcode), findsOneWidget);
  });
}
