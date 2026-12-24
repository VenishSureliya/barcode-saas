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
      lessThan(tester.getRect(find.text('Stock on hand · list price')).top),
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
      // dashboard down; the product row offers Add instead of a price.
      expect(find.text('Stock on hand · list price'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ProductSearch),
          matching: find.text(formatPaise(150000)),
        ),
        findsNothing,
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
    expect(find.text('Stock on hand · list price'), findsNothing);

    await tester.enterText(find.byType(ShadInput).first, '');
    await tester.pumpAndSettle();
    expect(find.text('Stock on hand · list price'), findsOneWidget);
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
    expect(find.text('Stock on hand · list price'), findsNothing);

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
}
