import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/product_detail_page.dart';
import 'package:app_shared/src/widgets/shell/top_bar.dart';
import 'package:app_shared/src/widgets/ui/app_back_button.dart';
import 'package:app_shared/src/widgets/ui/stat_tile.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app(Widget home) => ShadApp(theme: AppTheme.light(), home: home);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Product _discountProduct() => Product(
  id: 'p-detail',
  businessId: demoBusinessId,
  name: 'Discount Prod',
  unit: 'pc',
  costPaise: 3000,
  pricePaise: 11800,
  reorderPoint: 5,
  active: true,
  pricing: const PricingConfig.discount(
    mrpPaise: 10000,
    gstPercentage: 18,
    sellingDiscountPercentage: 0,
    purchasingDiscountPercentage: 40,
  ),
);

void main() {
  testWidgets('the phone top bar names the page without a logo mark', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(390, 844));
    await tester.pumpWidget(signedInApp(_app(const AuthGate())));
    await tester.pumpAndSettle();

    final Finder topBar = find.byType(TopBar);
    expect(
      find.descendant(of: topBar, matching: find.byIcon(LucideIcons.boxes)),
      findsNothing,
    );
    // The title starts at the bar's own gutter, not after a 34 px tile.
    expect(
      tester
          .getTopLeft(
            find.descendant(of: topBar, matching: find.text('Dashboard')),
          )
          .dx,
      closeTo(20, 1),
    );
  });

  testWidgets('the back arrow and its label share one vertical centre', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const Center(
          child: SizedBox(width: 300, child: AppBackButton(label: 'Inventory')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder icon = find.byIcon(LucideIcons.arrowLeft);
    final Finder label = find.text('Inventory');
    expect(tester.getCenter(icon).dy, closeTo(tester.getCenter(label).dy, 1));
    expect(
      tester.getSize(find.byType(AppBackButton)).height,
      AppTheme.controlHeight,
    );
  });

  testWidgets('product actions share the unified labelled action row', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(360, 1200));
    final SemanticsHandle semantics = tester.ensureSemantics();
    final Product product = _discountProduct();
    await tester.pumpWidget(
      signedInApp(_app(ProductDetailPage(product: product))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Finder name = find.text('Discount Prod');
    expect(name, findsOneWidget);
    // The name is smaller than the old 34 px page title so it sits calmly in
    // the page body while the three actions keep their own shared row.
    expect(tester.widget<Text>(name).style?.fontSize, lessThan(34));
    expect(tester.widget<Text>(name).style?.fontSize, greaterThanOrEqualTo(24));

    final List<Rect> actions = <Rect>[];
    for (final (String semanticLabel, String visibleLabel)
        in <(String, String)>[
          ('Stock for Discount Prod', 'Stock'),
          ('Edit Discount Prod', 'Edit'),
          ('Remove Discount Prod', 'Remove'),
        ]) {
      final Finder button = find.bySemanticsLabel(semanticLabel);
      expect(button, findsOneWidget, reason: semanticLabel);
      expect(
        find.descendant(of: button, matching: find.text(visibleLabel)),
        findsOneWidget,
        reason: visibleLabel,
      );
      expect(
        find.descendant(of: button, matching: find.byType(FittedBox)),
        findsNothing,
        reason: visibleLabel,
      );
      final Rect rect = tester.getRect(button);
      expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));
      expect(rect.right, lessThanOrEqualTo(340.5));
      actions.add(rect);
    }
    // All three labelled actions sit above the product name; they wrap onto
    // another row rather than clipping when the phone is narrow.
    final double actionsBottom = actions
        .map((Rect rect) => rect.bottom)
        .fold<double>(0, (double a, double b) => a > b ? a : b);
    expect(actions[2].right, closeTo(340, 0.5));
    expect(tester.getRect(name).top, greaterThan(actionsBottom));

    // Trash is an outline action with a red border and icon, never a red fill.
    final ShadButton removeButton = tester.widget<ShadButton>(
      find.descendant(
        of: find.bySemanticsLabel('Remove Discount Prod'),
        matching: find.byType(ShadButton),
      ),
    );
    expect(removeButton.variant, ShadButtonVariant.outline);
    expect(removeButton.foregroundColor, isNotNull);

    // Product figures use ruled space rather than four white boxes.
    expect(find.byType(StatTile), findsNothing);
    semantics.dispose();
  });

  testWidgets('the product page survives 200 % text on a phone', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(320, 1600));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      signedInApp(_app(ProductDetailPage(product: _discountProduct()))),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Discount Prod'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.bySemanticsLabel('Edit Discount Prod'), findsOneWidget);
  });
}
