import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _button(String label) =>
    ShadButton(height: 48, onPressed: () {}, child: Text(label));

void main() {
  testWidgets('a second run of actions starts at the same left edge', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          actions: <Widget>[
            _button('Import'),
            _button('Stock ledger'),
            _button('Add product'),
          ],
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder button(String label) => find.widgetWithText(ShadButton, label);

    final double first = tester.getTopLeft(button('Import')).dx;
    final double second = tester.getTopLeft(button('Stock ledger')).dx;
    final double third = tester.getTopLeft(button('Add product')).dx;

    expect(first, closeTo(20, 0.5));
    expect(second, greaterThan(first));
    // The third button wraps; it must sit under the first, not centred under
    // the longer run above it.
    expect(
      tester.getTopLeft(button('Add product')).dy,
      greaterThan(tester.getTopLeft(button('Stock ledger')).dy),
    );
    expect(third, closeTo(first, 0.5));
  });

  testWidgets('a wide page keeps the same side margins as the dashboard', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const PageScaffold(children: <Widget>[Text('body')]),
      ),
    );
    await tester.pumpAndSettle();

    // 48 px gutter on each side, no centred 1280 px island with extra space.
    expect(tester.getTopLeft(find.text('body')).dx, closeTo(48, 0.5));
    expect(tester.getSize(find.text('body')).width, closeTo(1920 - 96, 0.5));
  });
}
