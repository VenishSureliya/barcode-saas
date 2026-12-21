import 'package:app_shared/testing.dart';
import 'package:app_web/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the dashboard', (WidgetTester tester) async {
    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();

    expect(find.text('Outlets this month'), findsOneWidget);
    expect(find.text('Needs restocking'), findsOneWidget);
  });

  testWidgets('switching a destination swaps the screen', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(signedInApp(const WebApp()));
      await tester.pumpAndSettle();

      expect(find.text('Outlets this month'), findsOneWidget);

      await tester.ensureVisible(find.text('Inventory').last);
      await tester.tap(find.text('Inventory').last);
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Add product'), findsOneWidget);
      expect(find.text('Search name or barcode'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('wide layout renders the rail and the business name', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();

    expect(find.text('Workspace'), findsOneWidget);
    expect(find.text('Outlets this month'), findsOneWidget);
    expect(find.text('Sureliya Traders'), findsWidgets);
  });
}
