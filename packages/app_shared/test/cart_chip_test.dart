import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/product_search.dart';
import 'package:app_shared/src/widgets/shell/bottom_bar.dart';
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
  testWidgets('the floating cart chip follows the app and can be dismissed', (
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

    expect(find.text('View cart'), findsOneWidget);
    expect(find.textContaining('1 item · '), findsOneWidget);

    // It stays over other pages.
    await tester.tap(_inBar('Inventory'));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Dismiss cart'));
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsNothing);

    // Any change to the basket brings it back.
    await tester.tap(_inBar('Dashboard'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.text('View cart'), findsOneWidget);
    expect(find.textContaining('2 items · '), findsOneWidget);

    // Tapping it opens the cart page, where the chip is not repeated.
    await tester.tap(find.text('View cart'));
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.text('View cart'), findsNothing);
    expect(find.byType(ProductSearch), findsNothing);
    expect(
      tester
          .widgetList<ShadInput>(find.byType(ShadInput))
          .last
          .controller
          ?.text,
      '2',
    );
  });
}
