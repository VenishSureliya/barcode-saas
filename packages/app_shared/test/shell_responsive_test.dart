import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/shell/cart_chip.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Shell = ({GoRouter router, DemoStore store});

Future<_Shell> _shellWithCart(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final DemoStore store = DemoStore();
  final GoRouter router = buildAppRouter(
    session: demoSession,
    member: demoMember,
    initialLocation: AppPath.dashboard,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: demoSession, member: demoMember, child: child),
  );
  await tester.pumpWidget(
    signedInApp(
      ShadApp.router(theme: AppTheme.light(), routerConfig: router),
      repository: store,
      store: store,
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
      .read(saleBasketProvider.notifier)
      .add(demoProducts[1]);
  await tester.pumpAndSettle();
  return (router: router, store: store);
}

EdgeInsets _pagePadding(WidgetTester tester) {
  final SingleChildScrollView scroll = tester.widget<SingleChildScrollView>(
    find
        .descendant(
          of: find.byType(PageScaffold),
          matching: find.byType(SingleChildScrollView),
        )
        .first,
  );
  return scroll.padding! as EdgeInsets;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PageScaffold adds the reported cart strip inset to its bottom', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const CartStripInset(
          height: 120,
          child: PageScaffold(children: <Widget>[Text('body')]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_pagePadding(tester).bottom, 56 + 120);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const PageScaffold(children: <Widget>[Text('body')]),
      ),
    );
    await tester.pumpAndSettle();
    expect(_pagePadding(tester).bottom, 56);
  });

  testWidgets('a stock form scrolls its save action clear of the cart strip', (
    WidgetTester tester,
  ) async {
    final _Shell shell = await _shellWithCart(tester);
    shell.router.go(AppPath.productStock('p2'));
    await tester.pumpAndSettle();

    expect(find.byType(CartChip), findsOneWidget);
    expect(find.text('View cart'), findsOneWidget);

    final Finder save = find.byKey(const Key('stock-save'));
    expect(save, findsOneWidget);
    final Rect chip = tester.getRect(find.byType(CartChip));
    expect(_pagePadding(tester).bottom, closeTo(56 + chip.height + 12, 1));

    final Finder scrollView = find.descendant(
      of: find.byType(PageScaffold),
      matching: find.byType(SingleChildScrollView),
    );
    final ScrollableState scrollable = tester.state(
      find
          .descendant(of: scrollView.first, matching: find.byType(Scrollable))
          .first,
    );
    scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
    await tester.pumpAndSettle();

    final Rect saveRect = tester.getRect(save);
    final Rect chipRect = tester.getRect(find.byType(CartChip));
    expect(saveRect.height, greaterThanOrEqualTo(48));
    expect(saveRect.bottom, lessThanOrEqualTo(chipRect.top));

    // Tapping the action proves it is not covered by the floating strip: the
    // form answers with its own validation message.
    await tester.tap(save);
    await tester.pump();
    expect(find.text('Pick the outlet the stock is at.'), findsOneWidget);
  });

  testWidgets(
    'the cart inset grows with 200 % text and clears on the cart page',
    (WidgetTester tester) async {
      final _Shell shell = await _shellWithCart(
        tester,
        size: const Size(390, 900),
        textScale: 2,
      );
      shell.router.go(AppPath.productStock('p2'));
      await tester.pumpAndSettle();

      final CartChip chipWidget = tester.widget<CartChip>(
        find.byType(CartChip),
      );
      expect(chipWidget.onHeightChanged, isNotNull);
      final Rect chip = tester.getRect(find.byType(CartChip));
      expect(chip.height, greaterThan(64));
      expect(_pagePadding(tester).bottom, closeTo(56 + chip.height + 12, 1));

      // The Cart page carries the basket itself, so the strip is hidden and the
      // page keeps only its ordinary bottom padding.
      shell.router.go(AppPath.cart);
      await tester.pumpAndSettle();
      expect(find.byType(CartChip), findsNothing);
      expect(_pagePadding(tester).bottom, 56);
    },
  );
}
