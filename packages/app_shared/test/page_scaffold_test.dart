import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/ui/app_back_button.dart';
import 'package:app_shared/src/widgets/ui/app_icon_action.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/src/widgets/ui/page_action.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

PageAction _action(String label, {bool primary = false}) => PageAction(
  label: label,
  icon: LucideIcons.plus,
  primary: primary,
  onPressed: () {},
);

void main() {
  testWidgets('on a phone the page actions are compact icons in one row', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          actions: <Widget>[
            _action('Import'),
            _action('Stock ledger'),
            _action('Add product', primary: true),
          ],
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final List<Rect> rects = <Rect>[];
    for (final String label in <String>[
      'Import',
      'Stock ledger',
      'Add product',
    ]) {
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      final Rect rect = tester.getRect(button);
      expect(rect.width, AppTheme.controlHeight);
      expect(rect.height, AppTheme.controlHeight);
      expect(rect.right, lessThanOrEqualTo(370.5));
      rects.add(rect);
    }
    // One line, not three full-width rows.
    expect(rects[1].top, closeTo(rects[0].top, 0.5));
    expect(rects[2].top, closeTo(rects[0].top, 0.5));
    expect(rects[1].left - rects[0].right, closeTo(Space.sm, 0.5));
    expect(rects[2].right, closeTo(370, 0.5));

    final ShadButton add = tester.widget<ShadButton>(
      find
          .descendant(
            of: find.byType(AppIconAction),
            matching: find.byType(ShadButton),
          )
          .last,
    );
    expect(add.variant, ShadButtonVariant.primary);
    semantics.dispose();
  });

  testWidgets('a phone back link and compact actions share one row', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          leading: const AppBackButton(label: 'Inventory'),
          actions: <Widget>[
            _action('Open file'),
            _action('Review', primary: true),
          ],
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect back = tester.getRect(find.byType(AppBackButton));
    final Rect open = tester.getRect(find.bySemanticsLabel('Open file'));
    final Rect review = tester.getRect(find.bySemanticsLabel('Review'));
    expect(back.right, lessThanOrEqualTo(open.left));
    expect(open.top, closeTo(review.top, 0.5));
    expect(open.center.dy, closeTo(back.center.dy, 1));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a wide page keeps labelled action buttons on one right row', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          actions: <Widget>[
            _action('Import'),
            _action('Add product', primary: true),
          ],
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

  testWidgets('inventory actions are compact icons on one line on a phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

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
    double? previousRight;
    double? rowTop;
    for (final String label in labels) {
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      final Rect rect = tester.getRect(button);
      expect(rect.width, AppTheme.controlHeight, reason: label);
      expect(rect.height, AppTheme.controlHeight, reason: label);
      expect(rect.right, lessThanOrEqualTo(370.5), reason: label);
      rowTop ??= rect.top;
      expect(rect.top, closeTo(rowTop, 0.5), reason: label);
      if (previousRight != null) {
        expect(rect.left - previousRight, closeTo(Space.sm, 0.5));
      }
      previousRight = rect.right;

      final AppIconAction icon = tester.widget<AppIconAction>(
        find.byWidgetPredicate(
          (Widget widget) => widget is AppIconAction && widget.label == label,
        ),
      );
      expect(icon.primary, label == 'Add product', reason: label);
      expect(
        tester
            .widget<ShadButton>(
              find.descendant(
                of: find.byWidgetPredicate(
                  (Widget widget) =>
                      widget is AppIconAction && widget.label == label,
                ),
                matching: find.byType(ShadButton),
              ),
            )
            .variant,
        label == 'Add product'
            ? ShadButtonVariant.primary
            : ShadButtonVariant.outline,
        reason: label,
      );
    }
    expect(previousRight, closeTo(370, 0.5));
    semantics.dispose();
  });

  testWidgets('all five inventory icons still fit a 320 px phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const InventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final String label in <String>[
      'Import',
      'Labels',
      'Prices',
      'Stock ledger',
      'Add product',
    ]) {
      final Rect rect = tester.getRect(find.bySemanticsLabel(label));
      expect(rect.left, greaterThanOrEqualTo(20));
      expect(rect.right, lessThanOrEqualTo(300.5));
      expect(rect.height, AppTheme.controlHeight);
    }
    semantics.dispose();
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
