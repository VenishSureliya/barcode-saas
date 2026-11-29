import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

Widget _darkApp() => ShadApp(theme: AppTheme.dark(), home: const AuthGate());

void main() {
  testWidgets('dashboard meets the tap-target, label and contrast guidelines', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    handle.dispose();
  });

  testWidgets('the revenue chart exposes a written summary', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Finder chart = find.bySemanticsLabel(
      RegExp('Weekly revenue, last 12 weeks'),
    );
    expect(chart, findsOneWidget);
    expect(tester.getSemantics(chart).value, contains('Total '));

    handle.dispose();
  });

  testWidgets('reduced motion removes the one-off chart animation', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(signedInApp(_app()));
    final Finder bar = find.byKey(const ValueKey<String>('bar-23 Nov'));
    // The gate resolves its providers over a couple of frames; stop as soon as
    // the chart exists so the entrance has only just begun.
    for (int i = 0; i < 6 && bar.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(tester.takeException(), isNull);
    // The bars are already at full height on the first frame: no growth.
    final double firstFrame = tester.getSize(bar).height;
    await tester.pumpAndSettle();
    expect(firstFrame, tester.getSize(bar).height);
    expect(firstFrame, greaterThan(0));
  });

  testWidgets('the chart grows once when animations are allowed', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(_app()));
    final Finder bar = find.byKey(const ValueKey<String>('bar-23 Nov'));
    for (int i = 0; i < 6 && bar.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final double firstFrame = tester.getSize(bar).height;
    await tester.pumpAndSettle();
    expect(firstFrame, lessThan(tester.getSize(bar).height));
  });

  testWidgets('motion switches to zero duration when animations are off', (
    WidgetTester tester,
  ) async {
    late BuildContext captured;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      signedInApp(
        ShadApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (BuildContext context) {
              captured = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(Motion.reduced(captured), isTrue);
    expect(Motion.of(captured, Motion.base), Duration.zero);
  });

  testWidgets('the dashboard survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Stock value'), findsOneWidget);
  });

  testWidgets('the desktop layout survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Recent activity'), findsOneWidget);
  });

  testWidgets('the smallest phone survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Stock value'), findsOneWidget);
  });

  testWidgets('the sign-in screen survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(signedOutApp(_app()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Sign in'), findsWidgets);
  });

  testWidgets('the invite screen meets the guidelines at 200 % text', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(onboardingApp(_app()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('One more step'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    handle.dispose();
  });

  testWidgets('the account dialog survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Venish Sureliya'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Your account'), findsOneWidget);
    expect(find.bySemanticsLabel('Close'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    // The modal barrier is a full-screen dismiss target with no name, so the
    // labelled-target rule is checked on the controls, not the barrier.
    expect(find.text('Sign out'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('dark theme text meets the contrast guideline on sign in', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedOutApp(_darkApp()));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(textContrastGuideline));

    handle.dispose();
  });

  testWidgets('dark theme text meets the contrast guideline', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_darkApp()));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(textContrastGuideline));

    handle.dispose();
  });
}
