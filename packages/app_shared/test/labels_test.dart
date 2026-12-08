import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/labels/label_sheet_preview.dart';
import 'package:app_shared/src/screens/labels_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app(Widget home, {List<Product>? products, Set<String>? stockedIds}) =>
    signedInApp(
      ShadApp(theme: AppTheme.light(), home: home),
      products: products,
      stockedIds: stockedIds,
    );

Product _product({
  required String id,
  required String name,
  String? barcode = '0123456789012',
  String? category,
  bool active = true,
}) => Product(
  id: id,
  businessId: demoBusinessId,
  name: name,
  unit: 'pc',
  barcode: barcode,
  category: category,
  costPaise: 50000,
  pricePaise: 120000,
  reorderPoint: 4,
  active: active,
);

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('the sheet explains what it left out', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1800));

    await tester.pumpWidget(
      _app(
        const LabelsScreen(),
        products: <Product>[
          _product(id: 'p1', name: 'Basalt Keyboard', category: 'Desk'),
          _product(id: 'p2', name: 'Paper Cups', barcode: null),
          _product(id: 'p3', name: 'Idle Fan'),
          _product(
            id: 'p4',
            name: 'Retired Mug',
            barcode: 'RET1',
            active: false,
          ),
        ],
        stockedIds: <String>{'p1', 'p4'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Barcode labels'), findsOneWidget);
    expect(find.text('Desk'), findsOneWidget);
    expect(find.text('never moved at this outlet'), findsOneWidget);
    expect(find.text('nothing a scanner could read'), findsOneWidget);
    expect(find.text('removed from the catalogue'), findsOneWidget);
    expect(find.byType(LabelSheetPreview), findsOneWidget);
  });

  testWidgets('choosing an outlet changes the sheet and the count', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1800));

    // The outer test app answers every outlet with both products; this inner
    // scope is the database distinguishing Station Road from Main Road.
    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          overrides: [
            stockedProductIdsProvider.overrideWith(
              (Ref ref, String? outletId) async =>
                  outletId == demoSecondOutletId
                  ? <String>{'p2'}
                  : <String>{'p1', 'p2'},
            ),
          ],
          child: ShadApp(theme: AppTheme.light(), home: const LabelsScreen()),
        ),
        products: <Product>[
          _product(id: 'p1', name: 'Basalt Keyboard'),
          _product(id: 'p2', name: 'Solstice Lamp'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('products'), findsOneWidget);

    await tester.tap(find.text('Station Road'));
    await tester.pumpAndSettle();

    expect(find.text('one product'), findsOneWidget);
    expect(find.text('All outlets'), findsOneWidget);
  });

  testWidgets('nothing to label says so and disables export', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1400));

    await tester.pumpWidget(_app(const LabelsScreen(), stockedIds: <String>{}));
    await tester.pumpAndSettle();

    expect(find.text('Nothing to label yet'), findsOneWidget);
    expect(find.byType(LabelSheetPreview), findsNothing);

    final ShadButton export = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Export PDF'),
    );
    expect(export.enabled, isFalse);
  });

  testWidgets('a phone at 200 % text keeps the choices readable', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app(const LabelsScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Barcode labels'), findsOneWidget);
    expect(find.text('All outlets'), findsOneWidget);
  });
}
