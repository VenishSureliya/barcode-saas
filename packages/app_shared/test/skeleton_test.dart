import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/async_content.dart';
import 'package:app_shared/src/widgets/ui/skeleton.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _loadingPanel({double height = 320}) => ShadApp(
  theme: AppTheme.light(),
  home: SizedBox(
    width: 640,
    height: height,
    child: AsyncContent<int>(
      value: const AsyncLoading<int>(),
      onRetry: () {},
      builder: (int value) => const SizedBox.shrink(),
    ),
  ),
);

void main() {
  testWidgets('a waiting panel reserves its space with skeleton shapes', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_loadingPanel());
    await tester.pump();

    // The space the answer will take is already greyed in, and it is announced
    // as loading rather than left silent.
    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.byType(ShadProgress), findsNothing);

    // The shapes shimmer while the answer is still on its way: each one is
    // wrapped in an animated gradient.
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
      ShadApp(
        theme: AppTheme.light(),
        home: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: SizedBox(
            width: 640,
            height: 200,
            child: Skeleton(child: SkeletonPanel()),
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

  testWidgets('the panel fits every height a screen reserves', (
    WidgetTester tester,
  ) async {
    for (final double height in <double>[80, 96, 140, 180, 260, 320, 420]) {
      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light(),
          home: SizedBox(
            width: 640,
            height: height,
            child: const Skeleton(child: SkeletonPanel()),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull, reason: 'height $height');
    }
  });
}
