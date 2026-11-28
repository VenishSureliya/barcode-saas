import 'package:app_mobile/main.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigates from the dashboard to another section', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(const MobileApp()));
    await tester.pumpAndSettle();

    expect(find.text('Stock value'), findsOneWidget);

    await tester.tap(find.text('Inventory').last);
    await tester.pumpAndSettle();
    expect(find.text('This section is not part of the demo.'), findsOneWidget);

    await tester.tap(find.text('Back to dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Stock value'), findsOneWidget);
  });
}
