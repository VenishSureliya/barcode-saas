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
}
