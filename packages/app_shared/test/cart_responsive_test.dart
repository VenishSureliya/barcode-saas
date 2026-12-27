import 'dart:math' as math;

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/cart_screen.dart';
import 'package:app_shared/src/widgets/shell/cart_chip.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _shellWithCart(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final GoRouter router = buildAppRouter(
    session: demoSession,
    member: demoMember,
    initialLocation: AppPath.dashboard,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: demoSession, member: demoMember, child: child),
  );
  await tester.pumpWidget(
    signedInApp(ShadApp.router(theme: AppTheme.light(), routerConfig: router)),
  );
  await tester.pumpAndSettle();
  final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(AppChrome)),
  );
  container.read(saleBasketProvider.notifier).add(demoProducts[1]);
  await tester.pumpAndSettle();
}

Widget _till() => routedApp(AppPath.cart);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cart strip restacks at 200 % text without shrinking labels', (
    WidgetTester tester,
  ) async {
    await _shellWithCart(tester, size: const Size(320, 900), textScale: 2);

    expect(tester.takeException(), isNull);
    final Rect chip = tester.getRect(find.byType(CartChip));
    expect(
      find.descendant(
        of: find.byType(CartChip),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );

    final Finder viewLabel = find.bySemanticsLabel(
      RegExp('^View cart, 1 item'),
    );
    expect(viewLabel, findsOneWidget);
    final Finder viewButton = find.ancestor(
      of: viewLabel,
      matching: find.byType(AppPressable),
    );
    final Rect view = tester.getRect(viewButton);
    expect(view.width, greaterThanOrEqualTo(chip.width - 32));
    expect(view.height, greaterThanOrEqualTo(48));
    expect(
      find.ancestor(
        of: find.text('View cart'),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );
    expect(
      tester.getSize(find.text('View cart')).height,
      greaterThanOrEqualTo(30),
    );
    final RenderParagraph viewText = tester.renderObject<RenderParagraph>(
      find.text('View cart'),
    );
    expect(viewText.didExceedMaxLines, isFalse);

    // The summary and X keep the top row; the primary action sits beneath it
    // at full width with its natural 200 % text height.
    final Rect summaryText = tester.getRect(find.text('In cart'));
    final Rect dismiss = tester.getRect(find.bySemanticsLabel('Remove cart'));
    expect(summaryText.bottom, lessThanOrEqualTo(view.top));
    expect(dismiss.bottom, lessThanOrEqualTo(view.top));

    final double restingHeight = chip.height;
    await tester.tap(find.bySemanticsLabel('Remove cart'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final Finder removeLabel = find.bySemanticsLabel(
      RegExp(r'^Remove cart and all items$'),
    );
    expect(removeLabel, findsOneWidget);
    final Finder removeButton = find.ancestor(
      of: removeLabel,
      matching: find.byType(AppPressable),
    );
    final Rect remove = tester.getRect(removeButton);
    expect(remove.width, greaterThanOrEqualTo(chip.width - 32));
    expect(remove.height, greaterThanOrEqualTo(48));
    expect(
      find.ancestor(of: find.text('Remove'), matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(
      tester.getSize(find.text('Remove')).height,
      greaterThanOrEqualTo(30),
    );
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Remove'))
          .didExceedMaxLines,
      isFalse,
    );
    expect(
      tester.getRect(find.byType(CartChip)).height,
      greaterThan(restingHeight),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey<String>('cart-chip'))).bottom,
      closeTo(chip.bottom, 0.5),
    );
  });

  testWidgets('a 320 px cart line at 200 % text wraps above its controls', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_till());
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.text('Basket')))
        .read(scanServiceProvider)
        .reportGunScan('8901234567891');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Finder name = find.text('Solstice Desk Lamp');
    final Finder note = find.textContaining('· 3 at this outlet');
    expect(name, findsOneWidget);
    expect(note, findsOneWidget);
    final RenderParagraph nameText = tester.renderObject<RenderParagraph>(name);
    final RenderParagraph noteText = tester.renderObject<RenderParagraph>(note);
    expect(nameText.didExceedMaxLines, isFalse);
    expect(noteText.didExceedMaxLines, isFalse);
    expect(nameText.size.width, greaterThan(200));

    final Finder increase = find.bySemanticsLabel(
      'Increase quantity of Solstice Desk Lamp',
    );
    final Finder decrease = find.bySemanticsLabel(
      'Decrease quantity of Solstice Desk Lamp',
    );
    final Rect inc = tester.getRect(
      find.ancestor(of: increase, matching: find.byType(AppPressable)),
    );
    final Rect dec = tester.getRect(
      find.ancestor(of: decrease, matching: find.byType(AppPressable)),
    );
    final Rect remove = tester.getRect(
      find.bySemanticsLabel('Remove Solstice Desk Lamp'),
    );
    for (final Rect target in <Rect>[inc, dec, remove]) {
      expect(target.width, greaterThanOrEqualTo(48));
      expect(target.height, greaterThanOrEqualTo(48));
    }
    // Controls sit below the full-width details instead of squeezing them.
    expect(inc.top, greaterThan(tester.getRect(note).bottom));
    expect(dec.top, greaterThan(tester.getRect(note).bottom));
    expect(remove.top, greaterThan(tester.getRect(note).bottom));
  });

  testWidgets('the unknown-code action uses the dark-theme link colour', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      signedInApp(ShadApp(theme: AppTheme.dark(), home: const CartScreen())),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(CartScreen)))
        .read(scanServiceProvider)
        .reportGunScan('0000000000000');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Add it'), findsOneWidget);
    final Text action = tester.widget<Text>(find.text('Add it'));
    expect(action.style?.color, AppTheme.dark().link);
    expect(action.style?.color, BrandColor.linkOnDark);
    final Icon icon = tester.widget<Icon>(find.byIcon(LucideIcons.circlePlus));
    expect(icon.color, AppTheme.dark().link);

    // The link clears AA on both the dark paper and the raised card it can be
    // painted over, unlike the old raw primary fill colour.
    final Color link = action.style!.color!;
    double contrast(Color a, Color b) {
      final double la = a.computeLuminance();
      final double lb = b.computeLuminance();
      final double hi = math.max(la, lb);
      final double lo = math.min(la, lb);
      return (hi + .05) / (lo + .05);
    }

    final ShadColorScheme scheme = AppTheme.dark().colorScheme;
    expect(contrast(link, scheme.background), greaterThanOrEqualTo(4.5));
    expect(contrast(link, scheme.card), greaterThanOrEqualTo(4.5));
  });
}
