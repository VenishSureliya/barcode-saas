import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/ui/app_back_button.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/src/widgets/ui/page_action.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

PageAction _action(String label, {bool primary = false}) => PageAction(
  label: label,
  icon: LucideIcons.plus,
  primary: primary,
  onPressed: () {},
);

void main() {
  testWidgets('on a phone page actions keep their words and wrap cleanly', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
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

    expect(tester.takeException(), isNull);
    final Set<double> rows = <double>{};
    for (final String label in <String>[
      'Import',
      'Stock ledger',
      'Add product',
    ]) {
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      // The visible word stays on screen; it is not an icon-only control.
      expect(
        find.descendant(of: button, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      expect(
        find.descendant(of: button, matching: find.byType(FittedBox)),
        findsNothing,
        reason: label,
      );
      final Rect rect = tester.getRect(button);
      expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));
      expect(rect.left, greaterThanOrEqualTo(19.5), reason: label);
      expect(rect.right, lessThanOrEqualTo(300.5), reason: label);
      rows.add(rect.top);
    }
    // Multiple labelled actions wrap onto rows instead of overflowing.
    expect(rows.length, greaterThan(1));

    ShadButton buttonFor(String label) => tester.widget<ShadButton>(
      find.descendant(
        of: find.bySemanticsLabel(label),
        matching: find.byType(ShadButton),
      ),
    );
    expect(buttonFor('Add product').variant, ShadButtonVariant.primary);
    expect(buttonFor('Import').variant, ShadButtonVariant.outline);
    semantics.dispose();
  });

  testWidgets('labelled phone actions survive 320 px at 200 % text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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

    expect(tester.takeException(), isNull);
    for (final String label in <String>[
      'Import',
      'Stock ledger',
      'Add product',
    ]) {
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      expect(
        find.descendant(of: button, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      final Rect rect = tester.getRect(button);
      expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));
      expect(rect.right, lessThanOrEqualTo(300.5), reason: label);
    }
    semantics.dispose();
  });

  testWidgets('a phone page drops the back row and rule, keeping actions', (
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

    // The top bar names the page and the platform gesture handles Back, so a
    // phone gets no Back link, no hairline and no second header row.
    expect(find.byType(AppBackButton), findsNothing);
    final Rect open = tester.getRect(find.bySemanticsLabel('Open file'));
    final Rect review = tester.getRect(find.bySemanticsLabel('Review'));
    final Rect body = tester.getRect(find.text('body'));
    expect(open.top, closeTo(review.top, 0.5));
    expect(review.right, closeTo(370, 0.5));
    expect(body.top, greaterThan(open.bottom));
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('page filters sit below the actions as quiet tabs', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: PageScaffold(
          actions: <Widget>[_action('Add product', primary: true)],
          filters: <Widget>[
            ChoiceChips<String>(
              values: const <String>['Today', 'Last 7 days'],
              selected: 'Today',
              labelOf: (String value) => value,
              onChoose: (_) {},
            ),
          ],
          children: const <Widget>[Text('body')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect action = tester.getRect(find.bySemanticsLabel('Add product'));
    final Rect filter = tester.getRect(find.text('Last 7 days'));
    final Rect body = tester.getRect(find.text('body'));
    expect(filter.top, greaterThan(action.bottom));
    expect(body.top, greaterThan(filter.bottom));
    // Filters are not ShadButtons: they are tab text with their own control.
    expect(
      find.ancestor(
        of: find.text('Last 7 days'),
        matching: find.byType(ShadButton),
      ),
      findsNothing,
    );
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

  testWidgets('inventory actions show every label and wrap on a phone', (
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

    expect(tester.takeException(), isNull);
    const List<String> labels = <String>[
      'Import',
      'Labels',
      'Prices',
      'Stock ledger',
      'Add product',
    ];
    final Set<double> rows = <double>{};
    for (final String label in labels) {
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      expect(
        find.descendant(of: button, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      final Rect rect = tester.getRect(button);
      expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));
      expect(rect.left, greaterThanOrEqualTo(19.5), reason: label);
      expect(rect.right, lessThanOrEqualTo(370.5), reason: label);
      rows.add(rect.top);

      final ShadButton shadButton = tester.widget<ShadButton>(
        find.descendant(of: button, matching: find.byType(ShadButton)),
      );
      expect(
        shadButton.variant,
        label == 'Add product'
            ? ShadButtonVariant.primary
            : ShadButtonVariant.outline,
        reason: label,
      );
    }
    expect(rows.length, greaterThan(1));
    semantics.dispose();
  });

  testWidgets('all five inventory actions still fit a 320 px phone', (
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
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      expect(
        find.descendant(of: button, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      final Rect rect = tester.getRect(button);
      expect(rect.left, greaterThanOrEqualTo(19.5), reason: label);
      expect(rect.right, lessThanOrEqualTo(300.5), reason: label);
      expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));
    }
    semantics.dispose();
  });

  testWidgets('inventory actions keep their labels at 200 % text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues(<String, Object>{});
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
      final Finder button = find.bySemanticsLabel(label);
      expect(button, findsOneWidget, reason: label);
      expect(
        find.descendant(of: button, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      expect(
        find.descendant(of: button, matching: find.byType(FittedBox)),
        findsNothing,
        reason: label,
      );
      expect(tester.getRect(button).height, greaterThanOrEqualTo(48));
    }
    semantics.dispose();
  });

  testWidgets('a chosen filter is a selected tab, not a button', (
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

    AppPressable tab(String label) => tester.widget<AppPressable>(
      find.ancestor(of: find.text(label), matching: find.byType(AppPressable)),
    );

    Finder pill(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byType(AnimatedContainer),
    );

    ShapeDecoration fill(String label) =>
        tester.widget<AnimatedContainer>(pill(label)).decoration!
            as ShapeDecoration;

    final ShadColorScheme scheme = AppTheme.light().colorScheme;

    expect(find.byType(ShadButton), findsNothing);
    expect(tester.getSize(find.byType(AppPressable).first).height, 48);
    expect(tester.getSize(pill('Today')).height, 38);
    expect(fill('Today').color, scheme.primary);
    // An unchosen pill rests on the same paper hue it fades to on hover, so
    // the pointer entering never passes through a dark frame.
    expect(fill('7 days').color, AppTheme.hidden(scheme.background));
    // In a loose parent the options keep their intrinsic width and sit side
    // by side instead of stretching into stacked full-width bars.
    expect(
      tester.getTopLeft(find.text('7 days')).dx,
      greaterThan(tester.getTopRight(find.text('Today')).dx),
    );
    expect(
      tester.getTopLeft(find.text('7 days')).dy,
      closeTo(tester.getTopLeft(find.text('Today')).dy, 0.5),
    );
    expect(
      tester.getSize(find.byType(AppPressable).first).width,
      lessThan(200),
    );
    expect(tab('Today').selected, isTrue);
    expect(tab('7 days').selected, isFalse);

    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();

    expect(tab('Today').selected, isFalse);
    expect(tab('7 days').selected, isTrue);
  });
}
