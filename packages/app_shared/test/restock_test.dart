import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/restock_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A signed-in screen inside the real app shell, the way every other test
/// mounts one: `signedInApp` supplies the data, `ShadApp` the theme.
Widget _app(Widget home) =>
    signedInApp(ShadApp(theme: AppTheme.light(), home: home));

/// The same page, reached through the app's router, so a link inside it opens
/// the real destination.
Widget _routed(String at) => routedApp(at);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('a half-written draft is ignored instead of failing the page', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      RestockDraftStore.keyFor(demoBusinessId): '{not json',
    });

    expect(await RestockDraftStore().read(demoBusinessId), isEmpty);
  });

  testWidgets('the plan turns two low lines into quantities and a cost', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));

    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    // p1 is empty against a line of 12; p2 has 12 against a line of 20.
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    expect(find.text('₹50,400'), findsOneWidget);
    expect(find.text('₹7,200'), findsOneWidget);

    // Two items, 20 units, ₹57,600 at cost.
    expect(find.text('2'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('₹57,600'), findsOneWidget);
  });

  testWidgets('an edited quantity moves the line, the units and the cost', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));

    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    // The first row is the empty keyboard, so its field holds the suggestion.
    final Finder field = find.byType(ShadInput).first;
    await tester.enterText(field, '6');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('₹25,200'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);
    expect(find.text('₹32,400'), findsOneWidget);
  });

  testWidgets('a draft is read back for this business', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    SharedPreferences.setMockInitialValues(<String, Object>{
      RestockDraftStore.keyFor(demoBusinessId): '{"p1":4}',
    });

    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    // 4 keyboards and 8 lamps: 12 units, ₹16,800 + ₹7,200.
    expect(find.text('12'), findsOneWidget);
    expect(find.text('₹24,000'), findsOneWidget);
  });

  testWidgets('copy puts the whole list, totals first, on the clipboard', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Copy list'));
    await tester.pumpAndSettle();

    expect(copied, isNotNull);
    expect(copied, contains('2 items · 20 units · ₹57,600 at cost'));
    expect(copied, contains('Basalt 65% Keyboard — 12 pc'));
    expect(copied, contains('Solstice Desk Lamp — 8 pc'));
    expect(find.text('Copied the list'), findsOneWidget);
  });

  testWidgets('the dashboard opens the planner', (WidgetTester tester) async {
    _sized(tester, const Size(1200, 2000));

    await tester.pumpWidget(_routed(AppPath.dashboard));
    await tester.pumpAndSettle();

    // The panel is far down a long page. The page itself is the outer scroll
    // view; a panel may hold one of its own.
    await tester.scrollUntilVisible(
      find.text('Plan a restock'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Plan a restock'));
    await tester.pumpAndSettle();

    expect(find.text('The order'), findsOneWidget);
    expect(find.text('Purchase list'), findsOneWidget);
  });

  testWidgets('a phone at 200 % text keeps the purchase list usable', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));

    await tester.pumpWidget(
      _app(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(390, 900),
            textScaler: TextScaler.linear(2),
          ),
          child: RestockScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.byIcon(LucideIcons.clipboardCopy), findsOneWidget);
  });

  testWidgets('an order with nothing left to buy cannot be copied', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    SharedPreferences.setMockInitialValues(<String, Object>{
      RestockDraftStore.keyFor(demoBusinessId): '{"p1":0,"p2":0}',
    });

    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    final ShadButton button = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Copy list'),
    );
    expect(button.onPressed, isNull);
    expect(find.text('0'), findsWidgets);
  });
}
