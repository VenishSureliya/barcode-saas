import 'package:app_web/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders the desktop shell', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WebApp()));

    expect(find.text('Scanning SaaS'), findsOneWidget);
    expect(find.text('No scans yet'), findsOneWidget);
  });

  testWidgets('a gun scan reaches the shared stream', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: WebApp()));

    await tester.enterText(find.byType(TextField), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('123456'), findsOneWidget);
  });
}
