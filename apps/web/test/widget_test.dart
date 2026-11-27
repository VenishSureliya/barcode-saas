import 'package:app_web/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the desktop scan console', (WidgetTester tester) async {
    await tester.pumpWidget(const WebApp());

    expect(find.textContaining('desktop'), findsWidgets);
    expect(find.text('Scan input'), findsOneWidget);
    expect(find.text('No scans yet'), findsOneWidget);
  });
}
