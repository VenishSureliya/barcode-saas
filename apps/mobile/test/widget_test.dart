import 'package:app_mobile/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders the mobile scan screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MobileApp());

    expect(find.textContaining('mobile'), findsWidgets);
    expect(find.text('No scans yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('123456'), findsOneWidget);
  });
}
