import 'package:app_shared/testing.dart';
import 'package:app_web/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the headline metrics', (WidgetTester tester) async {
    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();

    expect(find.text('Stock value'), findsOneWidget);
    expect(find.text('Needs restocking'), findsOneWidget);
  });

  testWidgets('switching the activity tab swaps the feed', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();

    expect(find.text('Aurora Wireless Earbuds'), findsOneWidget);

    await tester.ensureVisible(find.text('Stocked in'));
    await tester.tap(find.text('Stocked in'));
    await tester.pumpAndSettle();

    expect(find.text('Nimbus Office Chair'), findsOneWidget);
  });

  testWidgets('wide layout renders the rail and side-by-side panels', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(find.text('Search products, SKUs...'), findsOneWidget);
    expect(find.text('Revenue'), findsOneWidget);
    expect(find.text('Stock by category'), findsOneWidget);
  });
}
