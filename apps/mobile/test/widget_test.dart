import 'package:app_mobile/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigates from the dashboard to another section', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MobileApp()));

    expect(find.text('Stock value'), findsOneWidget);

    await tester.tap(find.text('Inventory').last);
    await tester.pumpAndSettle();
    expect(find.text('This section is not part of the demo.'), findsOneWidget);

    await tester.tap(find.text('Back to dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Stock value'), findsOneWidget);
  });
}
