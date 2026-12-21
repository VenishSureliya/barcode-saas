import 'package:app_mobile/main.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigates from the dashboard to another section', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(signedInApp(const MobileApp()));
      await tester.pumpAndSettle();

      expect(find.text('Outlets this month'), findsOneWidget);

      await tester.tap(find.text('Inventory').last);
      await tester.pumpAndSettle();
      expect(find.text('Inventory'), findsWidgets);
      expect(find.bySemanticsLabel('Add product'), findsOneWidget);

      await tester.tap(find.text('Dashboard').last);
      await tester.pumpAndSettle();
      expect(find.text('Outlets this month'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('pulling down reloads the page', (WidgetTester tester) async {
    int reads = 0;
    await tester.pumpWidget(
      signedInApp(const MobileApp(), onDashboardRead: () => reads += 1),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);

    await tester.drag(
      find.text('Stock on hand · list price'),
      const Offset(0, 320),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(reads, 2);
  });

  testWidgets('the page follows the finger and settles back', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(const MobileApp()));
    await tester.pumpAndSettle();

    final Finder hero = find.text('Stock on hand · list price');
    final double restingY = tester.getTopLeft(hero).dy;

    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(hero),
    );
    await gesture.moveBy(const Offset(0, 140));
    await tester.pump();

    // The page itself moved down with the drag, and the gap says what happens
    // if the finger is lifted now.
    expect(tester.getTopLeft(hero).dy, greaterThan(restingY + 60));
    expect(find.text('Release to refresh'), findsOneWidget);

    await gesture.up();
    await tester.pumpAndSettle();

    // The loader collapsed and the page returned to its own place.
    expect(
      tester.getTopLeft(hero).dy,
      moreOrLessEquals(restingY, epsilon: 0.5),
    );
    expect(find.text('Release to refresh'), findsNothing);
  });
}
