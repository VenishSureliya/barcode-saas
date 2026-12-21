import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _button(String label) =>
    ShadButton(height: 48, onPressed: () {}, child: Text(label));

void main() {
  testWidgets('on a phone the page actions fill the width in one column', (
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

    final Rect first = tester.getRect(button('Import'));
    final Rect second = tester.getRect(button('Stock ledger'));
    final Rect third = tester.getRect(button('Add product'));

    for (final Rect rect in <Rect>[first, second, third]) {
      expect(rect.left, closeTo(20, 0.5));
      expect(rect.right, closeTo(370, 0.5));
      expect(rect.height, AppTheme.controlHeight);
    }
    expect(second.top - first.bottom, closeTo(Space.sm, 0.5));
    expect(third.top - second.bottom, closeTo(Space.sm, 0.5));
  });

  testWidgets('a wide page keeps action buttons on one right-aligned row', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          actions: <Widget>[_button('Import'), _button('Add product')],
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect first = tester.getRect(
      find.widgetWithText(ShadButton, 'Import'),
    );
    final Rect second = tester.getRect(
      find.widgetWithText(ShadButton, 'Add product'),
    );
    expect(first.top, closeTo(second.top, 0.5));
    expect(second.right, closeTo(1100 - Space.huge, 0.5));
  });

  testWidgets('inventory actions are all outlines except the one errand', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    const List<String> labels = <String>[
      'Import',
      'Labels',
      'Prices',
      'Stock ledger',
      'Add product',
    ];
    double? previousBottom;
    for (final String label in labels) {
      final Finder button = find.widgetWithText(ShadButton, label);
      expect(button, findsOneWidget, reason: label);
      final Rect rect = tester.getRect(button);
      expect(rect.left, closeTo(20, 0.5), reason: label);
      expect(rect.right, closeTo(370, 0.5), reason: label);
      expect(rect.height, AppTheme.controlHeight, reason: label);
      if (previousBottom != null) {
        expect(rect.top - previousBottom, closeTo(Space.sm, 0.5));
      }
      previousBottom = rect.bottom;
    }

    for (final String label in labels.take(4)) {
      expect(
        tester
            .widget<ShadButton>(find.widgetWithText(ShadButton, label))
            .variant,
        ShadButtonVariant.outline,
        reason: label,
      );
    }
    expect(
      tester
          .widget<ShadButton>(find.widgetWithText(ShadButton, 'Add product'))
          .variant,
      ShadButtonVariant.primary,
    );
  });

  testWidgets('a chosen chip is secondary and the rest are outlines', (
    WidgetTester tester,
  ) async {
    String selected = 'Today';
    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return Align(
              alignment: Alignment.topLeft,
              child: ChoiceChips<String>(
                values: const <String>['Today', '7 days'],
                selected: selected,
                labelOf: (String value) => value,
                onChoose: (String value) => setState(() => selected = value),
              ),
            );
          },
        ),
      ),
    );

    ShadButton button(String label) =>
        tester.widget<ShadButton>(find.widgetWithText(ShadButton, label));

    expect(button('Today').variant, ShadButtonVariant.secondary);
    expect(button('7 days').variant, ShadButtonVariant.outline);

    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();

    expect(button('Today').variant, ShadButtonVariant.outline);
    expect(button('7 days').variant, ShadButtonVariant.secondary);
  });
}
