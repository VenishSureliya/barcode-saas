import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/dashboard_screen.dart';
import 'package:app_shared/src/widgets/dashboard/dashboard_loading.dart';
import 'package:app_shared/src/widgets/dashboard/sales_chart.dart';
import 'package:app_shared/src/widgets/ui/async_content.dart';
import 'package:app_shared/src/widgets/ui/data_table.dart';
import 'package:app_shared/src/widgets/ui/skeleton.dart';
import 'package:app_shared/src/widgets/ui/stat_tile.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _waitingTable({double height = 320}) => ShadApp(
  theme: AppTheme.light(),
  home: SizedBox(
    width: 640,
    height: height,
    child: const AsyncContent<int>(
      value: AsyncLoading<int>(),
      skeleton: AppTableSkeleton(
        rows: 2,
        columns: <AppColumn>[
          AppColumn('Product', flex: 4),
          AppColumn('Price', flex: 2, numeric: true),
        ],
      ),
      onRetry: _ignore,
      builder: _empty,
    ),
  ),
);

void _ignore() {}

Widget _empty(int value) => const SizedBox.shrink();

Widget _dashboardLoading({double width = 390, double height = 844}) => ShadApp(
  theme: AppTheme.light(),
  home: SizedBox(
    width: width,
    height: height,
    child: const SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: DashboardLoading(owner: true),
    ),
  ),
);

void main() {
  testWidgets('a waiting block keeps the table it is replacing', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_waitingTable());
    await tester.pump();

    // The headings are words, not bars: only the cells are waiting.
    expect(find.text('Product'), findsOneWidget);
    expect(find.text('Price'), findsOneWidget);
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.byType(ShadProgress), findsNothing);

    // The shapes shimmer while the answer is still on its way.
    expect(
      find.descendant(
        of: find.byType(SkeletonBox),
        matching: find.byType(AnimatedBuilder),
      ),
      findsWidgets,
    );
    await tester.pump(const Duration(milliseconds: 400));

    handle.dispose();
  });

  testWidgets('the skeleton holds still when motion is reduced', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ShadApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: SizedBox(
            width: 640,
            height: 200,
            child: Skeleton(child: SalesChartSkeleton(plotHeight: 140)),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(SkeletonBox), findsWidgets);

    // Reduced motion keeps the placeholders but drops the moving highlight,
    // so nothing shimmers for a person who asked for stillness.
    expect(
      find.descendant(
        of: find.byType(SkeletonBox),
        matching: find.byType(AnimatedBuilder),
      ),
      findsNothing,
    );
  });

  testWidgets('the dashboard placeholder is the dashboard', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_dashboardLoading());
    await tester.pump();

    // Every panel the real page draws is here, under the same heading, and the
    // four-tile strip is four tiles - not one generic block.
    for (final String title in <String>[
      'Revenue',
      'Recent activity',
      'Outlets this month',
      'Needs restocking',
    ]) {
      expect(find.text(title), findsWidgets, reason: title);
    }
    expect(find.byType(StatTileSkeleton), findsNWidgets(4));
    expect(find.byType(AppTableSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the placeholder headings are the ones the page shows', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_dashboardLoading(width: 1440, height: 2000));
    await tester.pump();

    final List<String> loading = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text text) => text.data ?? '')
        .where((String text) => text.isNotEmpty)
        .toList();

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const DashboardScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final List<String> loaded = tester
        .widgetList<Text>(find.byType(Text))
        .map((Text text) => text.data ?? '')
        .where((String text) => text.isNotEmpty)
        .toList();

    for (final String title in <String>[
      'Revenue',
      'Recent activity',
      'Outlets this month',
      'Needs restocking',
    ]) {
      expect(loading, contains(title));
      expect(loaded, contains(title));
    }
  });
}
