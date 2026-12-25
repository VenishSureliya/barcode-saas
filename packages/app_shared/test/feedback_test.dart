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
}
