import 'package:app_mobile/main.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigates from the dashboard to another section', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(const MobileApp()));
    await tester.pumpAndSettle();

    expect(find.text('Outlets this month'), findsOneWidget);

    await tester.tap(find.text('Inventory').last);
    await tester.pumpAndSettle();
    expect(find.text('Inventory'), findsWidgets);
    expect(find.text('Owner · edits apply immediately'), findsOneWidget);

    await tester.tap(find.text('Dashboard').last);
    await tester.pumpAndSettle();
    expect(find.text('Outlets this month'), findsOneWidget);
  });

  testWidgets('pulling down reloads the page', (WidgetTester tester) async {
    int reads = 0;
    await tester.pumpWidget(
      signedInApp(const MobileApp(), onDashboardRead: () => reads += 1),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);

    await tester.drag(find.text('Revenue · today'), const Offset(0, 320));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(reads, 2);
  });
}
