import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/screens/restock_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) =>
    signedInApp(ShadApp(theme: AppTheme.light(), home: home));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('restock meets the tap-target and label guidelines', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 1200));
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('restock steppers carry names and step by semantics', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const RestockScreen()));
    await tester.pumpAndSettle();

    final Finder decrease = find.bySemanticsLabel(
      'Decrease order quantity for Basalt 65% Keyboard',
    );
    final Finder increase = find.bySemanticsLabel(
      'Increase order quantity for Basalt 65% Keyboard',
    );
    expect(decrease, findsOneWidget);
    expect(increase, findsOneWidget);
    expect(
      find.bySemanticsLabel('Decrease order quantity for Solstice Desk Lamp'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Increase order quantity for Solstice Desk Lamp'),
      findsOneWidget,
    );
    final Rect decreaseRect = tester.getRect(decrease);
    final Rect increaseRect = tester.getRect(increase);
    expect(decreaseRect.width, greaterThanOrEqualTo(48));
    expect(decreaseRect.height, greaterThanOrEqualTo(48));
    expect(increaseRect.width, greaterThanOrEqualTo(48));
    expect(increaseRect.height, greaterThanOrEqualTo(48));

    await tester.tap(decrease);
    await tester.pumpAndSettle();
    expect(find.text('11'), findsOneWidget);
    expect(find.text('19'), findsOneWidget);
    expect(find.text('₹53,400'), findsOneWidget);

    await tester.tap(increase);
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('₹57,600'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('inventory search carries its accessible name', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const InventoryScreen()));
    await tester.pumpAndSettle();

    final Finder field = find.bySemanticsLabel(
      'Search products by name or barcode',
    );
    expect(field, findsOneWidget);
    expect(find.bySemanticsLabel('Search name or barcode'), findsNothing);
    expect(
      tester.getSemantics(field).label,
      'Search products by name or barcode',
    );
    expect(
      tester.widget<ShadInput>(find.byType(ShadInput).first).textInputAction,
      TextInputAction.search,
    );
    handle.dispose();
  });
}
