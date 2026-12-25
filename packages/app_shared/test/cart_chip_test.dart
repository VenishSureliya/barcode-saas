import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/product_search.dart';
import 'package:app_shared/src/widgets/shell/bottom_bar.dart';
import 'package:app_shared/src/widgets/shell/cart_chip.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef _Shell = ({GoRouter router, Widget app});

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

Finder _inBar(String label) =>
    find.descendant(of: find.byType(BottomBar), matching: find.text(label));

void main() {
  testWidgets('the cart strip fills the width and confirms removal in place', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(find.text('View cart'), findsNothing);

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '');
    await tester.pumpAndSettle();

    expect(find.text('In cart'), findsOneWidget);
    expect(find.text('View cart'), findsOneWidget);
    expect(find.textContaining('1 item \u00b7 '), findsOneWidget);

    // The strip fills the phone gutters rather than shrinking around its text.
    final Size chip = tester.getSize(find.byType(CartChip));
    expect(chip.width, closeTo(390 - Space.md * 2, .5));
    expect(chip.height, greaterThanOrEqualTo(64));
    expect(
      tester.getRect(find.byType(CartChip)).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(BottomBar)).top),
    );

    // It stays over other pages.
    await tester.tap(_inBar('Inventory'));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsOneWidget);

    // The first X tap slides the strip left and reveals Remove in the same chip.
    final double viewLeft = tester.getTopLeft(find.text('View cart')).dx;
    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove cart and all items'), findsOneWidget);
    expect(find.text('View cart'), findsOneWidget);
    expect(tester.getTopLeft(find.text('View cart')).dx, lessThan(viewLeft));

    // X again cancels the confirmation and slides the strip back.
    await tester.tap(find.bySemanticsLabel('Cancel removing cart'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove cart and all items'), findsNothing);
    expect(tester.getTopLeft(find.text('View cart')).dx, closeTo(viewLeft, .5));

    // Confirm Remove clears the sale and hides the chip.
    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Remove cart and all items'));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsNothing);
    expect(find.text('In cart'), findsNothing);
    expect(find.bySemanticsLabel('Cart, empty'), findsOneWidget);

    // A new item starts a fresh sale and brings the chip back in its normal
    // state.
    await tester.tap(_inBar('Dashboard'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('In cart'), findsOneWidget);
    expect(find.textContaining('1 item \u00b7 '), findsOneWidget);

    // Changing the basket while the confirmation is open cancels it.
    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove cart and all items'), findsOneWidget);
    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove cart and all items'), findsNothing);
    expect(find.textContaining('2 items \u00b7 '), findsOneWidget);

    // Tapping View cart opens the Cart page, where the chip is not repeated.
    await tester.tap(find.text('View cart'));
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.text('View cart'), findsNothing);
    expect(find.text('In cart'), findsNothing);
    // The cart page now carries the same product search as the home page.
    expect(find.byType(ProductSearch), findsOneWidget);
    expect(find.text('Search products to sell'), findsOneWidget);
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);
  });

  testWidgets('the cart strip clears itself after three seconds', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('In cart'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('In cart'), findsNothing);
    expect(find.text('View cart'), findsNothing);
    // The cart itself is still there; only the strip stepped aside.
    expect(find.bySemanticsLabel('Cart, 1 item'), findsOneWidget);

    // The next change to the sale brings the strip back for another look.
    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.text('In cart'), findsOneWidget);
    expect(find.textContaining('2 items \u00b7 '), findsOneWidget);
  });

  testWidgets('the cart strip stays put while removal is being confirmed', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();

    // Opening the Remove option pauses the three-second auto-hide, so the
    // strip cannot vanish while the reader is deciding.
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Remove cart and all items'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsOneWidget);
    expect(find.bySemanticsLabel('Remove cart and all items'), findsOneWidget);
    expect(find.bySemanticsLabel('Cart, 1 item'), findsOneWidget);

    // Cancelling returns to the normal strip and starts the idle timer again.
    await tester.tap(find.bySemanticsLabel('Cancel removing cart'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsNothing);
    expect(find.bySemanticsLabel('Cart, 1 item'), findsOneWidget);
  });

  testWidgets('the cart strip lifts above the on-screen keyboard', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();

    final Rect resting = tester.getRect(find.byType(CartChip));

    // An open keyboard covers the bottom of the window instead of resizing the
    // app frame.
    tester.view.viewInsets = const FakeViewPadding(bottom: 360);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(find.byType(BottomBar), findsNothing);
    final Rect lifted = tester.getRect(find.byType(CartChip));
    expect(lifted.bottom, closeTo(1200 - 360 - Space.md, .5));
    expect(lifted.bottom, lessThan(resting.bottom - 200));

    // Closing the keyboard restores the tab bar and the strip's resting place.
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.byType(BottomBar), findsOneWidget);
    expect(
      tester.getRect(find.byType(CartChip)).bottom,
      closeTo(resting.bottom, .5),
    );
  });

  testWidgets('the cart strip survives 200% text on a 320 px phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final _Shell shell = _shell();
    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Size chip = tester.getSize(find.byType(CartChip));
    expect(chip.width, closeTo(320 - Space.md * 2, .5));

    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Remove cart and all items'), findsOneWidget);
  });
}
