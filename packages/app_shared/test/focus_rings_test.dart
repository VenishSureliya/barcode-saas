import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/shell/business_switcher.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _shellWithCart(WidgetTester tester) async {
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

void _useKeyboardHighlights(WidgetTester tester) {
  final FocusHighlightStrategy previous =
      FocusManager.instance.highlightStrategy;
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = previous);
}

bool _hasFocusRing(WidgetTester tester, Finder scope, Color ring) {
  final Finder match = find.descendant(
    of: scope,
    matching: find.byWidgetPredicate((Widget widget) {
      Decoration? decoration;
      if (widget is AnimatedContainer) decoration = widget.decoration;
      if (widget is Container) decoration = widget.decoration;
      if (decoration is! ShapeDecoration) return false;
      final ShapeBorder shape = decoration.shape;
      if (shape is! RoundedSuperellipseBorder) return false;
      final BorderSide side = shape.side;
      return side.width == 2 && side.color == ring;
    }),
  );
  return match.evaluate().isNotEmpty;
}

Future<void> _focus(WidgetTester tester, Finder finder) async {
  final FocusNode node = Focus.of(tester.element(finder));
  node.requestFocus();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('every cart strip control shows a 2 px keyboard focus ring', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    _useKeyboardHighlights(tester);
    await _shellWithCart(tester);
    final Color ring = AppTheme.light().colorScheme.ring;

    Future<void> check(RegExp label) async {
      final Finder target = find.bySemanticsLabel(label);
      expect(target, findsOneWidget, reason: '$label');
      final Finder pressable = find.ancestor(
        of: target,
        matching: find.byType(AppPressable),
      );
      expect(pressable, findsOneWidget, reason: '$label');
      expect(_hasFocusRing(tester, pressable, ring), isFalse, reason: '$label');
      final Rect resting = tester.getRect(pressable);
      expect(resting.height, greaterThanOrEqualTo(48), reason: '$label');
      expect(resting.width, greaterThanOrEqualTo(48), reason: '$label');

      await _focus(tester, target);
      expect(_hasFocusRing(tester, pressable, ring), isTrue, reason: '$label');
      final Rect focused = tester.getRect(pressable);
      expect(focused.height, greaterThanOrEqualTo(48), reason: '$label');
      expect(focused.width, resting.width, reason: '$label');
    }

    await check(RegExp('^Open cart, 1 item'));
    await check(RegExp('^View cart, 1 item'));
    await check(RegExp(r'^Remove cart$'));

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Remove cart$')));
    await tester.pumpAndSettle();
    await check(RegExp(r'^Remove cart and all items$'));
  });

  testWidgets('business button and business rows show a keyboard focus ring', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    _useKeyboardHighlights(tester);

    await tester.pumpWidget(
      ProviderScope(
        child: ShadApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (BuildContext context) {
              return Center(
                child: BusinessNameButton(
                  session: demoSession,
                  current: demoMember,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Color ring = AppTheme.light().colorScheme.ring;
    final Finder buttonLabel = find.bySemanticsLabel(
      RegExp('^Business, Sureliya Traders'),
    );
    expect(buttonLabel, findsOneWidget);
    final Finder button = find.ancestor(
      of: buttonLabel,
      matching: find.byType(AppPressable),
    );
    expect(_hasFocusRing(tester, button, ring), isFalse);
    await _focus(tester, buttonLabel);
    expect(_hasFocusRing(tester, button, ring), isTrue);
    expect(tester.getRect(button).height, greaterThanOrEqualTo(48));

    await tester.tap(buttonLabel);
    await tester.pumpAndSettle();
    expect(find.text('Your businesses'), findsOneWidget);

    final Finder rowText = find.descendant(
      of: find.byType(AppDialog),
      matching: find.text('Sureliya Traders'),
    );
    expect(rowText, findsOneWidget);
    final Finder row = find.ancestor(
      of: rowText,
      matching: find.byType(AppPressable),
    );
    expect(_hasFocusRing(tester, row, ring), isFalse);
    await _focus(tester, rowText);
    expect(_hasFocusRing(tester, row, ring), isTrue);
    expect(tester.getRect(row).height, greaterThanOrEqualTo(48));
  });
}
