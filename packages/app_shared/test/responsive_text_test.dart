import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/metric_ledger.dart';
import 'package:app_shared/src/widgets/shell/bottom_bar.dart';
import 'package:app_shared/src/widgets/ui/count_badge.dart';
import 'package:app_shared/src/widgets/ui/data_table.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void _sized(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('bottom bar tabs wrap their labels at 200 % text', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(320, 640), textScale: 2);

    await tester.pumpWidget(
      ProviderScope(
        child: ShadApp(
          theme: AppTheme.light(),
          home: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  BottomBar(
                    destinations: destinationsFor(BusinessRole.owner),
                    selected: NavSection.dashboard,
                    onSelect: (_) {},
                    manageBadge: 2,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Finder bar = find.byType(BottomBar);
    // No FittedBox shrinks the tabs back down at 200 % text.
    expect(
      find.descendant(of: bar, matching: find.byType(FittedBox)),
      findsNothing,
    );
    // At 200 % the labels stay visible and wrap over as many lines as they
    // need; the bar grows instead of turning the navigation icon-only.
    for (final String label in <String>[
      'Dashboard',
      'Inventory',
      'Reports',
      'Manage',
      'Scan',
    ]) {
      final Finder text = find.descendant(of: bar, matching: find.text(label));
      expect(text, findsOneWidget, reason: label);
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
        text,
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: label);
      expect(paragraph.size.width, lessThanOrEqualTo(320), reason: label);
    }
    for (final String label in <String>[
      'Dashboard',
      'Inventory',
      'Reports',
      'Manage',
    ]) {
      final Finder target = find.bySemanticsLabel(label);
      expect(target, findsOneWidget, reason: label);
      final Rect rect = tester.getRect(target);
      expect(rect.width, greaterThanOrEqualTo(48), reason: label);
      expect(rect.height, greaterThanOrEqualTo(48), reason: label);
    }
    for (final IconData icon in <IconData>[
      LucideIcons.layoutDashboard,
      LucideIcons.boxes,
      LucideIcons.chartColumn,
      LucideIcons.building2,
      LucideIcons.scanBarcode,
    ]) {
      expect(
        find.descendant(of: bar, matching: find.byIcon(icon)),
        findsOneWidget,
        reason: '$icon',
      );
    }
    expect(
      find.descendant(of: bar, matching: find.byType(CountBadge)),
      findsOneWidget,
    );
    final Finder scan = find.bySemanticsLabel('Scan a barcode');
    expect(tester.getRect(scan).width, greaterThanOrEqualTo(48));
    expect(tester.getRect(scan).height, greaterThanOrEqualTo(48));

    final double actual = tester.getSize(bar).height;
    final double expected = BottomBar.heightOf(
      tester.element(find.byType(BottomBar)),
    );
    expect(actual, closeTo(expected, 1.0));
  });

  testWidgets(
    'the Manage approval badge stays on More when Manage folds into overflow',
    (WidgetTester tester) async {
      _sized(tester, const Size(320, 640), textScale: 2);

      await tester.pumpWidget(
        ProviderScope(
          child: ShadApp(
            theme: AppTheme.light(),
            home: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    BottomBar(
                      destinations: <NavDestination>[
                        ...destinationsFor(BusinessRole.owner),
                        const NavDestination(
                          NavSection.manage,
                          'Settings',
                          LucideIcons.building2,
                        ),
                      ],
                      selected: NavSection.dashboard,
                      onSelect: (_) {},
                      manageBadge: 3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final Finder bar = find.byType(BottomBar);
      expect(find.descendant(of: bar, matching: find.text('More')), findsOne);
      expect(
        find.descendant(of: bar, matching: find.text('Manage')),
        findsNothing,
      );
      // The badge lives on More because Manage is in its overflow list.
      final Finder badge = find.descendant(
        of: bar,
        matching: find.byType(CountBadge),
      );
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('3')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('More'), findsOneWidget);
      expect(find.bySemanticsLabel('Scan a barcode'), findsOneWidget);
      for (final String label in <String>[
        'Dashboard',
        'Inventory',
        'Reports',
        'More',
        'Scan',
      ]) {
        expect(
          find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
    },
  );

  testWidgets('count badge keeps its compact height at normal text', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 844));
    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const Center(child: CountBadge(text: '9+')),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CountBadge)).height, 17);
  });

  testWidgets('count badge grows with 200 % text instead of clipping it', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 844), textScale: 2);
    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const Center(child: CountBadge(text: '9+')),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Size badge = tester.getSize(find.byType(CountBadge));
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.text('9+'),
    );
    expect(badge.height, greaterThan(17));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.size.height, lessThanOrEqualTo(badge.height));
  });

  testWidgets('metric ledger wraps label, memo and value at 200 % text', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(320, 900), textScale: 2);
    const String label = 'Current stock value at list price';
    const String value = '₹12,34,567';
    const String memo = 'across all active outlets and categories';

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const Padding(
          padding: EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: MetricLedger(
              entries: <LedgerEntry>[
                LedgerEntry(label: label, value: value, memo: memo),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final String text in <String>[label, value, memo]) {
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
        find.text(text),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
    // The value is stacked under the label and memo instead of sharing a row.
    expect(
      tester.getTopLeft(find.text(value)).dy,
      greaterThan(tester.getTopLeft(find.text(memo)).dy),
    );
  });

  testWidgets('tables stack and wrap cells at 200 % text', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 1200), textScale: 2);
    const String name = 'Basalt 65% Mechanical Keyboard with a long name';
    const String price = '₹1,23,456';

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const Padding(
          padding: EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: AppTable(
              columns: <AppColumn>[
                AppColumn('Product'),
                AppColumn('Price', numeric: true),
              ],
              rows: <List<Widget>>[
                <Widget>[Text(name), Text(price)],
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final RenderParagraph nameParagraph = tester.renderObject<RenderParagraph>(
      find.text(name),
    );
    final RenderParagraph priceParagraph = tester.renderObject<RenderParagraph>(
      find.text(price),
    );
    expect(nameParagraph.didExceedMaxLines, isFalse);
    expect(priceParagraph.didExceedMaxLines, isFalse);
    // The lead cell's heading is not repeated in stacked mode, while the
    // labelled price column is named and sits under the product name.
    expect(find.text('Product'), findsNothing);
    expect(find.text('Price'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Price')).dy,
      greaterThan(tester.getTopLeft(find.text(name)).dy),
    );
  });

  testWidgets('normal-density desktop tables keep their column layout', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 800));
    const String name = 'Basalt 65% Mechanical Keyboard';
    const String price = '₹1,23,456';

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: const Padding(
          padding: EdgeInsets.all(16),
          child: AppTable(
            columns: <AppColumn>[
              AppColumn('Product'),
              AppColumn('Price', numeric: true),
            ],
            rows: <List<Widget>>[
              <Widget>[Text(name), Text(price)],
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Product'), findsOneWidget);
    expect(find.text('Price'), findsOneWidget);
    expect(
      tester.getCenter(find.text(name)).dy,
      closeTo(tester.getCenter(find.text(price)).dy, 0.5),
    );
    expect(
      tester.getTopLeft(find.text(price)).dx,
      greaterThan(tester.getTopLeft(find.text(name)).dx),
    );
  });
}
