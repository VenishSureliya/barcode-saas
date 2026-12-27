import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/product_search.dart';
import 'package:app_shared/src/widgets/ui/app_back_button.dart';
import 'package:app_shared/src/widgets/ui/app_row_button.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef _Shell = ({GoRouter router, Widget app});

/// The real router inside the real frame, so the dashboard search opens the
/// product page and the cart still leads to the Cart page.
_Shell _shell() {
  final GoRouter router = buildAppRouter(
    session: demoSession,
    member: demoMember,
    initialLocation: AppPath.dashboard,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: demoSession, member: demoMember, child: child),
  );
  return (
    router: router,
    app: signedInApp(
      ShadApp.router(theme: AppTheme.light(), routerConfig: router),
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _result(String name) =>
    find.descendant(of: find.byType(ProductSearch), matching: find.text(name));

Finder _resultRow(String name) =>
    find.ancestor(of: _result(name), matching: find.byType(AppRowButton));

void main() {
  testWidgets('the home page leads with product search', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    expect(find.byType(ProductSearch), findsOneWidget);
    expect(
      tester.getRect(find.byType(ProductSearch)).top,
      lessThan(tester.getRect(find.text('Total sales')).top),
    );
    expect(find.bySemanticsLabel('Search products to sell'), findsOneWidget);
  });

  testWidgets(
    'searching a product opens its page and system back returns home',
    (WidgetTester tester) async {
      _phone(tester);
      final _Shell shell = _shell();
      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(ShadInput).first, 'lamp');
      await tester.pumpAndSettle();

      expect(_result('Solstice Desk Lamp'), findsOneWidget);
      expect(_result('Basalt 65% Keyboard'), findsNothing);
      // Searching takes over the page below the bar instead of pushing the
      // dashboard down. The row carries the facts the counter needs before
      // opening the product: price, unit and stock at the chosen outlet.
      expect(find.text('Total sales'), findsNothing);
      expect(find.text('Selling from Main Road'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ProductSearch),
          matching: find.text(formatPaise(150000)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ProductSearch),
          matching: find.text('per pc'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ProductSearch),
          matching: find.text('Low stock: 3 pc at Main Road'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Add Solstice Desk Lamp to cart'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ProductSearch),
          matching: find.byType(AppSurface),
        ),
        findsNothing,
        reason: 'results sit on the page, not in another card',
      );

      await tester.tap(_resultRow('Solstice Desk Lamp'));
      await tester.pumpAndSettle();

      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.product('p2'),
      );
      expect(find.text('Add to cart'), findsOneWidget);
      // A phone detail page opens straight on the product, with no Back row.
      expect(find.byType(AppBackButton), findsNothing);
      expect(find.text('Back'), findsNothing);

      // The platform back gesture walks the same back target as the router.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.dashboard,
      );
    },
  );

  testWidgets('a barcode also finds the product', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, '8901234567891');
    await tester.pumpAndSettle();

    expect(_result('Solstice Desk Lamp'), findsOneWidget);
    expect(_result('Basalt 65% Keyboard'), findsNothing);
  });

  testWidgets('a search with no match says so', (WidgetTester tester) async {
    _phone(tester);
    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'zzz');
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.textContaining('No products match'),
      ),
      findsOneWidget,
    );
    expect(find.text('Total sales'), findsNothing);

    await tester.enterText(find.byType(ShadInput).first, '');
    await tester.pumpAndSettle();
    expect(find.text('Total sales'), findsOneWidget);
  });

  testWidgets('search adds to the cart, keeps searching, and updates the bar', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    expect(find.text('Total sales'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Add Solstice Desk Lamp to cart'));
    await tester.pumpAndSettle();

    // The Add button becomes the same - quantity + control as the product
    // page, and the results stay open for the next search.
    expect(_result('Solstice Desk Lamp'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Add Solstice Desk Lamp to cart'),
      findsNothing,
    );
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
    expect(find.bySemanticsLabel('Cart, 1 item'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);
    expect(find.bySemanticsLabel('Cart, 2 items'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
    expect(find.bySemanticsLabel('Cart, 1 item'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, 'keyboard');
    await tester.pumpAndSettle();
    expect(_result('Basalt 65% Keyboard'), findsOneWidget);
    expect(_result('Solstice Desk Lamp'), findsNothing);

    // The keyboard has none at Main Road, so its Add control is disabled.
    final Finder addKeyboard = find.bySemanticsLabel(
      'Add Basalt 65% Keyboard to cart',
    );
    expect(addKeyboard, findsOneWidget);
    final ShadButton addButton = tester.widget<ShadButton>(
      find.descendant(of: addKeyboard, matching: find.byType(ShadButton)),
    );
    expect(addButton.enabled, isFalse);

    // The top-bar cart is the way to the sale, and removing updates it.
    await tester.tap(find.bySemanticsLabel('Cart, 1 item'));
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Remove Solstice Desk Lamp'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Cart, empty'), findsOneWidget);
    expect(find.text('Nothing in the basket'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('search, add and adjust a product, then open the cart', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(_resultRow('Solstice Desk Lamp'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add to cart'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Cart, 2 items'));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    // The same basket the product page filled is now on the Cart page.
    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);
    // The Cart page carries the same product search for adding another item.
    expect(find.text('Search products to sell'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('multi-word search ignores order and punctuation', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    final Finder field = find.byType(ShadInput).first;

    await tester.enterText(field, 'desk lamp');
    await tester.pumpAndSettle();
    expect(_result('Solstice Desk Lamp'), findsOneWidget);
    expect(_result('Basalt 65% Keyboard'), findsNothing);

    await tester.enterText(field, 'LAMP-desk');
    await tester.pumpAndSettle();
    expect(_result('Solstice Desk Lamp'), findsOneWidget);

    await tester.enterText(field, '65 keyboard');
    await tester.pumpAndSettle();
    expect(_result('Basalt 65% Keyboard'), findsOneWidget);
    expect(_result('Solstice Desk Lamp'), findsNothing);

    // Both words must match the same product: nothing here has both a lamp
    // and a keyboard.
    await tester.enterText(field, 'lamp keyboard');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.textContaining('No products match'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a result with no stock says None in words and shows price', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'keyboard');
    await tester.pumpAndSettle();

    expect(_result('Basalt 65% Keyboard'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text('None at Main Road'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text(formatPaise(650000)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text('per pc'),
      ),
      findsOneWidget,
    );
    final Finder add = find.bySemanticsLabel('Add Basalt 65% Keyboard to cart');
    expect(add, findsOneWidget);
    final ShadButton button = tester.widget<ShadButton>(
      find.descendant(of: add, matching: find.byType(ShadButton)),
    );
    expect(button.enabled, isFalse);
  });

  testWidgets('search results do not overflow at 200 % text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    // Make the demo name long enough that one line cannot hold it.
    await tester.enterText(find.byType(ShadInput).first, 'solstice desk lamp');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_result('Solstice Desk Lamp'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text(formatPaise(150000)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text('Low stock: 3 pc at Main Road'),
      ),
      findsOneWidget,
    );
    expect(find.text('Selling from Main Road'), findsOneWidget);

    final Text name = tester.widget<Text>(
      find.descendant(
        of: find.byType(ProductSearch),
        matching: find.text('Solstice Desk Lamp'),
      ),
    );
    expect(name.maxLines, isNull);
    expect(name.overflow, isNot(TextOverflow.ellipsis));

    final Finder add = find.bySemanticsLabel('Add Solstice Desk Lamp to cart');
    expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(add).width, greaterThanOrEqualTo(48));
  });

  testWidgets('a search with no match offers Clear search and Add product', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'zzz');
    await tester.pumpAndSettle();

    final Finder clear = find.widgetWithText(ShadButton, 'Clear search');
    final Finder add = find.widgetWithText(ShadButton, 'Add product');
    expect(clear, findsOneWidget);
    expect(add, findsOneWidget);
    expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(add).height, greaterThanOrEqualTo(48));

    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(find.text('Total sales'), findsOneWidget);
    expect(
      tester.widget<ShadInput>(find.byType(ShadInput).first).controller?.text,
      isEmpty,
    );
  });

  testWidgets(
    'the no-result state opens Add product and keeps the return path',
    (WidgetTester tester) async {
      _phone(tester);
      final _Shell shell = _shell();
      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(ShadInput).first, 'zzz');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ShadButton, 'Add product'));
      await tester.pumpAndSettle();

      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.newProduct,
      );
    },
  );
}
