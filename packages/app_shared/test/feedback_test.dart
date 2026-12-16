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
