import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/sales_chart.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double light = la > lb ? la : lb;
  final double dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  final List<SalesPoint> points = <SalesPoint>[
    SalesPoint(
      at: DateTime(2026, 12, 1, 10),
      revenuePaise: 120000,
      saleCount: 2,
    ),
    SalesPoint(
      at: DateTime(2026, 12, 2, 10),
      revenuePaise: 80000,
      saleCount: 1,
    ),
  ];

  for (final ShadThemeData theme in <ShadThemeData>[
    AppTheme.light(),
    AppTheme.dark(),
  ]) {
    testWidgets(
      'the chart tooltip meta text stays readable in ${theme.brightness.name}',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ShadApp(
            theme: theme,
            home: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: SizedBox(
                width: 320,
                child: SalesChart(points: points, period: ReportPeriod.month),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder plot = find.byType(TrendLine);
        final Rect rect = tester.getRect(plot);
        await tester.tapAt(
          Offset(rect.left + rect.width * 0.25, rect.center.dy),
        );
        await tester.pumpAndSettle();

        final Finder tooltip = find.byKey(
          const ValueKey<String>('sales-chart-tooltip'),
        );
        expect(tooltip, findsOneWidget);
        final Color surface = theme.colorScheme.primary;
        final AppSurface card = tester.widget<AppSurface>(
          find.descendant(of: tooltip, matching: find.byType(AppSurface)),
        );
        expect(card.color, surface);

        final List<Text> texts = tester
            .widgetList<Text>(
              find.descendant(of: tooltip, matching: find.byType(Text)),
            )
            .toList();
        expect(texts.length, 3);
        for (final Text text in texts) {
          final Color color = text.style!.color!;
          expect(color, theme.colorScheme.primaryForeground);
          expect(color.a, 1);
          expect(_contrast(color, surface), greaterThanOrEqualTo(4.5));
        }
        final Text meta = tester.widget<Text>(
          find.descendant(of: tooltip, matching: find.text('2 sales')),
        );
        expect(meta.style!.fontSize, greaterThanOrEqualTo(11));
      },
    );
  }
}
