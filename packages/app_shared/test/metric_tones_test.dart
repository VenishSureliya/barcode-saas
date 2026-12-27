import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/metric_figure.dart';
import 'package:app_shared/src/widgets/ui/stat_tile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _host(Widget child) => ShadApp(
  theme: AppTheme.light(),
  home: Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: SizedBox(width: 240, child: child),
    ),
  ),
);

TextStyle _textStyle(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

void main() {
  testWidgets('a stat tile marks lead and alert with type, not a rule', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const StatTile(
          label: 'Revenue',
          value: '₹12,500',
          memo: 'today',
          lead: true,
        ),
      ),
    );
    final ShadThemeData theme = ShadTheme.of(
      tester.element(find.byType(StatTile)),
    );
    expect(_textStyle(tester, 'Revenue').color, theme.link);
    expect(_textStyle(tester, 'Revenue').fontWeight, FontWeight.w600);
    expect(_textStyle(tester, '₹12,500').color, isNot(theme.dangerText));
    expect(
      find.descendant(
        of: find.byType(StatTile),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      _host(
        const StatTile(
          label: 'Below reorder',
          value: '2',
          memo: 'restock needed',
          alert: true,
        ),
      ),
    );
    expect(_textStyle(tester, 'Below reorder').color, theme.dangerText);
    expect(_textStyle(tester, 'Below reorder').fontWeight, FontWeight.w600);
    expect(_textStyle(tester, '2').color, theme.dangerText);

    await tester.pumpWidget(
      _host(const StatTile(label: 'Sales', value: '8', memo: '8 receipts')),
    );
    expect(_textStyle(tester, 'Sales').color, theme.eyebrow.color);
    expect(_textStyle(tester, 'Sales').fontWeight, isNot(FontWeight.w600));
  });

  testWidgets('a metric figure marks lead and alert with type, not a rule', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const MetricFigure(
          label: 'On hand',
          value: '12 pc',
          memo: 'above the reorder point',
          lead: true,
        ),
      ),
    );
    final ShadThemeData theme = ShadTheme.of(
      tester.element(find.byType(MetricFigure)),
    );
    expect(_textStyle(tester, 'On hand').color, theme.link);
    expect(_textStyle(tester, 'On hand').fontWeight, FontWeight.w600);
    expect(_textStyle(tester, '12 pc').color, isNot(theme.dangerText));
    expect(
      find.descendant(
        of: find.byType(MetricFigure),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      _host(
        const MetricFigure(
          label: 'On hand',
          value: '0 pc',
          memo: 'below the reorder point',
          alert: true,
        ),
      ),
    );
    expect(_textStyle(tester, 'On hand').color, theme.dangerText);
    expect(_textStyle(tester, 'On hand').fontWeight, FontWeight.w600);
    expect(_textStyle(tester, '0 pc').color, theme.dangerText);
    expect(
      _textStyle(tester, 'below the reorder point').color,
      theme.dangerText,
    );
  });
}
