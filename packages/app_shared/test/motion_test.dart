import 'dart:async';

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/page_scaffold.dart';
import 'package:app_shared/src/widgets/ui/reveal.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _light(Widget home) => ShadApp(theme: AppTheme.light(), home: home);

void main() {
  test('motion keeps the three documented timings', () {
    expect(Motion.fast, const Duration(milliseconds: 100));
    expect(Motion.base, const Duration(milliseconds: 180));
    expect(Motion.slow, const Duration(milliseconds: 260));
  });

  testWidgets('the splash is one quiet brand fade with no drawing rule', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _light(const SplashScreen(label: 'Checking your session')),
    );

    expect(find.byType(BrandMark), findsOneWidget);
    expect(find.text('GStock'), findsOneWidget);
    expect(find.text('Checking your session'), findsOneWidget);
    expect(find.byType(RuleReveal), findsNothing);
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pump(const Duration(milliseconds: 100));
    final FadeTransition fade = tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(SplashScreen),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, greaterThan(0));
    expect(fade.opacity.value, lessThan(1));

    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(fade.opacity.value, 1);
  });

  testWidgets('reduced motion draws the splash immediately', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      _light(const SplashScreen(label: 'Checking your session')),
    );

    final FadeTransition fade = tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(SplashScreen),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1);
    expect(fade.opacity.status, AnimationStatus.completed);
  });

  testWidgets('app dialogs use the shared reduced-motion path', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    late BuildContext captured;
    await tester.pumpWidget(
      _light(
        Builder(
          builder: (BuildContext context) {
            captured = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    // Let the app's own first-frame transition finish so the dialog is the
    // only thing that can still animate.
    await tester.pumpAndSettle();

    unawaited(
      showAppDialog<void>(
        context: captured,
        builder: (BuildContext context) =>
            const AppDialog(title: Text('Remove the lamp?')),
      ),
    );
    await tester.pump();

    expect(find.text('Remove the lamp?'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion removes the page entrance', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      _light(const PageScaffold(children: <Widget>[Text('page body')])),
    );
    await tester.pump();

    expect(find.text('page body'), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
  });
}
