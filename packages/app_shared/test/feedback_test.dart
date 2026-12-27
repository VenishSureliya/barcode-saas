import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/feedback.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// A page with one control that raises the toast under test.
Widget _app(void Function(BuildContext context) raise) => ShadApp(
  theme: AppTheme.light(),
  home: Builder(
    builder: (BuildContext context) => Center(
      child: ShadButton(
        onPressed: () => raise(context),
        child: const Text('Open'),
      ),
    ),
  ),
);

void main() {
  testWidgets('a success carries a tick and its own words', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'Sale recorded',
          description: '₹1,300 at Main Road.',
          tone: AppToastTone.success,
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Sale recorded'), findsOneWidget);
    expect(find.text('₹1,300 at Main Road.'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleAlert), findsNothing);
  });

  testWidgets('a confirmation clears itself and keeps the nav bar clear', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int navTaps = 0;

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: Stack(
          children: <Widget>[
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 68,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => navTaps++,
                child: const Center(child: Text('Nav')),
              ),
            ),
            Center(
              child: Builder(
                builder: (BuildContext context) => ShadButton(
                  onPressed: () => showAppToast(
                    context,
                    title: 'Sale recorded',
                    description: 'Rs 1,500 at Main Road.',
                    tone: AppToastTone.success,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(Motion.base);

    expect(find.text('Sale recorded'), findsOneWidget);
    expect(find.bySemanticsLabel('Dismiss'), findsNothing);
    final Rect toast = tester.getRect(find.byType(ShadToast));
    final Rect nav = tester.getRect(find.text('Nav'));
    expect(toast.bottom, lessThanOrEqualTo(nav.top - 4));

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.text('Sale recorded'), findsNothing);
    expect(find.byType(ShadToast), findsNothing);
    await tester.tap(find.text('Nav'), warnIfMissed: false);
    await tester.pump();
    expect(navTaps, 1);
  });

  testWidgets('swiping right carries a toast off and fades it', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'Sale recorded',
          description: 'Rs 1,500 at Main Road.',
          tone: AppToastTone.success,
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final Offset start = tester.getCenter(find.text('Sale recorded'));
    final TestGesture drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(110, 0));
    await tester.pump();
    expect(
      tester.getCenter(find.text('Sale recorded')).dx,
      greaterThan(start.dx + 50),
    );

    await drag.moveBy(const Offset(240, 0));
    await tester.pump();
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    // Mid-trip it is still visible, further along in the swipe direction, and
    // fading as it leaves.
    expect(find.text('Sale recorded'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Sale recorded')).dx,
      greaterThan(start.dx + 150),
    );
    expect(
      tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.text('Sale recorded'),
              matching: find.byType(Opacity),
            ),
          )
          .any((Opacity opacity) => opacity.opacity < 1),
      isTrue,
    );

    await tester.pumpAndSettle();
    expect(find.text('Sale recorded'), findsNothing);
    expect(find.byType(ShadToast), findsNothing);
  });

  testWidgets('swiping left carries a toast off to the left', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'Sale recorded',
          tone: AppToastTone.success,
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final Offset start = tester.getCenter(find.text('Sale recorded'));
    final TestGesture drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(-110, 0));
    await tester.pump();
    await drag.moveBy(const Offset(-240, 0));
    await tester.pump();
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.text('Sale recorded'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Sale recorded')).dx,
      lessThan(start.dx - 100),
    );

    await tester.pumpAndSettle();
    expect(find.text('Sale recorded'), findsNothing);
    expect(find.byType(ShadToast), findsNothing);
  });

  testWidgets('a short slow swipe springs back and keeps the idle timer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'Sale recorded',
          tone: AppToastTone.success,
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final Offset start = tester.getCenter(find.text('Sale recorded'));
    await tester.timedDrag(
      find.text('Sale recorded'),
      const Offset(-40, 0),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sale recorded'), findsOneWidget);
    expect(
      tester.getCenter(find.text('Sale recorded')).dx,
      closeTo(start.dx, 0.5),
    );

    // The timer starts again after the failed swipe.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Sale recorded'), findsNothing);
  });

  testWidgets('holding a toast pauses its auto-hide until released', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'Sale recorded',
          tone: AppToastTone.success,
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final TestGesture hold = await tester.startGesture(
      tester.getCenter(find.text('Sale recorded')),
    );
    await tester.pump();

    // Past the three-second idle window, but the finger is still down.
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Sale recorded'), findsOneWidget);

    await hold.up();
    await tester.pumpAndSettle();
    expect(find.text('Sale recorded'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Sale recorded'), findsNothing);
  });

  testWidgets('a refusal is marked with the warning, not a tick', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(
        (BuildContext context) => showAppToast(
          context,
          title: 'The sale was not recorded',
          description: 'Cannot reach the server.',
          tone: AppToastTone.error,
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('The sale was not recorded'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleCheck), findsNothing);
  });

  test('a failure nobody wrote a sentence for still says what happened', () {
    expect(
      failureMessage(StateError('boom')),
      'Something went wrong. Nothing was saved. Try again.',
    );
    expect(
      failureMessage(const TenancyFailure('That barcode is already used.')),
      'That barcode is already used.',
    );
  });

  test('a read failure nobody wrote a sentence for hides the raw error', () {
    final String message = readFailureMessage(StateError('internal secret'));
    expect(message, isNot(contains('internal secret')));
    expect(message, contains('Check your connection'));
    expect(message, contains('try again'));
    expect(
      readFailureMessage(const TenancyFailure('That barcode is already used.')),
      'That barcode is already used.',
    );
    expect(
      readFailureMessage(const AuthFailure('Wrong email or password.')),
      'Wrong email or password.',
    );
    expect(
      readFailureMessage(const AccountSwitchFailure('Sign in again.')),
      'Sign in again.',
    );
    expect(
      readFailureMessage(
        StateError('internal secret'),
        fallback: 'The file could not be read. Try again.',
      ),
      'The file could not be read. Try again.',
    );
  });

  for (final ShadThemeData theme in <ShadThemeData>[
    AppTheme.light(),
    AppTheme.dark(),
  ]) {
    testWidgets(
      'an error toast stays readable in ${theme.brightness.name} theme',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ShadApp(
            theme: theme,
            home: Builder(
              builder: (BuildContext context) => Center(
                child: ShadButton(
                  onPressed: () => showAppToast(
                    context,
                    title: 'The sale was not recorded',
                    description:
                        'Cannot reach the server. Check your connection.',
                    tone: AppToastTone.error,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        final Color surface = theme.colorScheme.destructive;
        final Icon icon = tester.widget<Icon>(
          find.byIcon(LucideIcons.circleAlert),
        );
        final Color titleColor = tester
            .widget<Text>(find.text('The sale was not recorded'))
            .style!
            .color!;
        final Color descriptionColor = tester
            .widget<Text>(
              find.text('Cannot reach the server. Check your connection.'),
            )
            .style!
            .color!;

        expect(icon.color, theme.colorScheme.destructiveForeground);
        expect(_contrast(icon.color!, surface), greaterThanOrEqualTo(4.5));
        expect(titleColor.a, 1);
        expect(_contrast(titleColor, surface), greaterThanOrEqualTo(4.5));
        expect(descriptionColor.a, 1);
        expect(_contrast(descriptionColor, surface), greaterThanOrEqualTo(4.5));
      },
    );
  }
}

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double light = la > lb ? la : lb;
  final double dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}
