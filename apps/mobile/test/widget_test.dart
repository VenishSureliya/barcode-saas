import 'package:app_mobile/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('camera and gun scans share one list', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MobileApp()));

    await tester.enterText(find.byType(TextField), 'GUN-1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    await tester.tap(find.text('Simulate camera scan'));
    await tester.pump();

    expect(find.text('GUN-1'), findsOneWidget);
    expect(find.textContaining('DEMO'), findsOneWidget);
    expect(find.text('gun'), findsOneWidget);
    expect(find.text('camera'), findsOneWidget);
  });
}
