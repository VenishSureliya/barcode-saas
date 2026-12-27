import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/sale_confetti.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app(Widget home) => ShadApp(theme: AppTheme.light(), home: home);

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  late BuildContext captured;
  await tester.pumpWidget(
    _app(
      Builder(
        builder: (BuildContext context) {
          captured = context;
          return const SizedBox.expand();
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return captured;
}

void main() {
  testWidgets('the burst appears over the app and clears itself', (
    WidgetTester tester,
  ) async {
    final BuildContext context = await _pumpHost(tester);
    bool completed = false;

    final Future<void> done = showSaleConfetti(context, seed: 7);
    unawaited(
      done.then((_) {
        completed = true;
      }),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    expect(completed, isFalse);

    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);
    expect(completed, isFalse);

    await tester.pump(SaleConfetti.duration);
    await tester.pump();
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    expect(completed, isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    await done;
  });

  testWidgets('the burst never intercepts taps', (WidgetTester tester) async {
    int taps = 0;
    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) {
            captured = context;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const ColoredBox(
                color: BrandColor.paper,
                child: SizedBox.expand(),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Future<void> done = showSaleConfetti(captured, seed: 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);

    await tester.tapAt(const Offset(200, 250));
    await tester.pump();
    expect(taps, 1);

    final IgnorePointer ignore = tester.widget<IgnorePointer>(
      find.descendant(
        of: find.byKey(SaleConfetti.overlayKey),
        matching: find.byType(IgnorePointer),
      ),
    );
    expect(ignore.ignoring, isTrue);

    await tester.pump(SaleConfetti.duration);
    await tester.pump();
    await done;
  });

  testWidgets('the burst adds no semantics to the app', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();

    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (BuildContext context) {
            captured = context;
            return const Center(child: Text('Checkout'));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<String> labels() => find.semantics
        .byPredicate((SemanticsNode node) => node.label.isNotEmpty)
        .evaluate()
        .map((SemanticsNode node) => node.label)
        .toList();

    final List<String> before = labels();
    expect(before, contains('Checkout'));

    final Future<void> done = showSaleConfetti(captured, seed: 5);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(labels(), before);
    expect(
      find.descendant(
        of: find.byKey(SaleConfetti.overlayKey),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );

    await tester.pump(SaleConfetti.duration);
    await tester.pump();
    await done;
    handle.dispose();
  });

  testWidgets('reduced motion plays nothing and leaves no overlay', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final BuildContext context = await _pumpHost(tester);
    bool completed = false;

    final Future<void> done = showSaleConfetti(context, seed: 4);
    unawaited(
      done.then((_) {
        completed = true;
      }),
    );
    await tester.pump();

    expect(completed, isTrue);
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    await done;
  });

  testWidgets('turning on reduced motion mid-burst clears it at once', (
    WidgetTester tester,
  ) async {
    final BuildContext context = await _pumpHost(tester);
    bool completed = false;
    final Future<void> done = showSaleConfetti(context, seed: 6);
    unawaited(
      done.then((_) {
        completed = true;
      }),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    expect(completed, isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    await done;
  });

  testWidgets('disposing the calling context mid-burst is harmless', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> showCaller = ValueNotifier<bool>(true);
    addTearDown(showCaller.dispose);
    late BuildContext captured;
    await tester.pumpWidget(
      _app(
        ValueListenableBuilder<bool>(
          valueListenable: showCaller,
          builder: (BuildContext context, bool show, Widget? child) {
            if (!show) return const SizedBox.expand();
            return Builder(
              builder: (BuildContext context) {
                captured = context;
                return const SizedBox.expand();
              },
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    bool completed = false;
    final Future<void> done = showSaleConfetti(captured);
    unawaited(
      done.then((_) {
        completed = true;
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);

    showCaller.value = false;
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(completed, isFalse);

    await tester.pump(SaleConfetti.duration);
    await tester.pump();
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    expect(completed, isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    await done;
  });

  testWidgets('disposing the whole app mid-burst cleans up the overlay', (
    WidgetTester tester,
  ) async {
    final BuildContext context = await _pumpHost(tester);
    bool completed = false;
    final Future<void> done = showSaleConfetti(context, seed: 8);
    unawaited(
      done.then((_) {
        completed = true;
      }),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
    await tester.pump();
    expect(completed, isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    await done;
  });

  test('the celebration palette stays on brand blue and warm neutrals', () {
    expect(SaleConfetti.palette, contains(BrandColor.blue));
    final Set<Color> forbidden = <Color>{
      BrandColor.red,
      BrandColor.redOnDark,
      BrandColor.amber,
      BrandColor.amberSurface,
      BrandColor.amberOnDark,
      BrandColor.amberSurfaceOnDark,
    };
    for (final Color color in SaleConfetti.palette) {
      expect(forbidden, isNot(contains(color)));
    }
    expect(SaleConfetti.pieceCount, inInclusiveRange(24, 40));
    expect(SaleConfetti.duration.inMilliseconds, inInclusiveRange(700, 900));
  });

  testWidgets('mid-burst pixels are blue or warm neutral, never red or amber', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(600, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final GlobalKey boundary = GlobalKey();
    late BuildContext captured;
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: _app(
          Builder(
            builder: (BuildContext context) {
              captured = context;
              return const ColoredBox(color: BrandColor.paper);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Future<void> done = showSaleConfetti(captured, seed: 11);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);

    final RenderRepaintBoundary frame = tester.renderObject(
      find.byKey(boundary),
    );
    final ui.Image? image = await tester.runAsync(() => frame.toImage());
    final ByteData? bytes = await tester.runAsync<ByteData?>(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    image?.dispose();
    final Uint8List rgba = bytes!.buffer.asUint8List();

    int painted = 0;
    int warmSaturated = 0;
    for (int i = 0; i + 3 < rgba.length; i += 4) {
      final int r = rgba[i];
      final int g = rgba[i + 1];
      final int b = rgba[i + 2];
      if ((r - 0xF7).abs() + (g - 0xF3).abs() + (b - 0xEB).abs() > 20) {
        painted++;
      }
      if (r - b > 35) warmSaturated++;
    }

    expect(
      painted,
      greaterThan(300),
      reason: 'confetti pieces should be visible mid-burst',
    );
    expect(warmSaturated, 0, reason: 'red and amber are not celebratory');

    await tester.pump(SaleConfetti.duration);
    await tester.pump();
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    await done;
  });
}
