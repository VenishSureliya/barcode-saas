import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

Widget _darkApp() => ShadApp(theme: AppTheme.dark(), home: const AuthGate());

/// The text-field flag sits on a merged child, because the label node is the
/// merge boundary; walk down to find it.
bool _containsTextField(SemanticsNode node) {
  if (node.flagsCollection.isTextField) return true;

  bool found = false;
  node.visitChildren((SemanticsNode child) {
    found = _containsTextField(child);
    return !found;
  });
  return found;
}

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
    final Finder bars = find.byWidgetPredicate(
      (Widget widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('bar-'),
    );
    // The gate resolves its providers over a couple of frames; stop as soon as
    // the chart exists so the entrance has only just begun.
    for (int i = 0; i < 6 && bars.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final Key key = bars.evaluate().first.widget.key!;
    final Finder bar = find.byKey(key);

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
    final Finder bars = find.byWidgetPredicate(
      (Widget widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('bar-'),
    );
    for (int i = 0; i < 6 && bars.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final Key key = bars.evaluate().first.widget.key!;
    final Finder bar = find.byKey(key);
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
    expect(find.text('Outlets this month'), findsOneWidget);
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
    expect(find.text('Outlets this month'), findsOneWidget);
  });

  testWidgets('an open approvals list survives 200 % text scaling', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 2000);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      signedInApp(
        _app(),
        joins: <JoinRequest>[
          JoinRequest(
            id: 'j1',
            businessId: demoBusinessId,
            userId: '00000000-0000-0000-0000-0000000000e1',
            memberName: 'Asha Patel',
            role: BusinessRole.employee,
            status: RequestStatus.pending,
            requestedAt: DateTime(2026, 12, 7, 9),
          ),
        ],
        changes: <ChangeRequest>[
          ChangeRequest(
            id: 'r1',
            businessId: demoBusinessId,
            kind: ChangeKind.add,
            payload: const <String, Object?>{
              'name': 'Paper Cups',
              'unit': 'kg',
              'opening_qty': 4,
              'opening_outlet': demoSecondOutletId,
            },
            requestedBy: '00000000-0000-0000-0000-0000000000e1',
            requesterName: 'Asha Patel',
            status: RequestStatus.pending,
            requestedAt: DateTime(2026, 12, 7, 10),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('waiting for an owner'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Add Paper Cups'), findsOneWidget);
    expect(find.text('Approve'), findsNWidgets(2));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    handle.dispose();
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

  testWidgets('the onboarding screen meets the guidelines at 200 % text', (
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
    expect(find.text('Accounts'), findsOneWidget);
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

  // A text field without a name is announced as "text box" alone, and the
  // placeholder disappears behind typed text, so the drawn label has to reach
  // the field's own semantics node.
  testWidgets('sign-in fields carry the label drawn above them', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      signedOutApp(ShadApp(theme: AppTheme.light(), home: const AuthGate())),
    );
    await tester.pumpAndSettle();

    final List<SemanticsNode> fields = find
        .byType(ShadInput)
        .evaluate()
        .map(
          (Element element) =>
              tester.getSemantics(find.byWidget(element.widget)),
        )
        .toList();

    expect(fields, hasLength(2));
    expect(fields[0].label, contains('Email'));
    expect(fields[1].label, contains('Password'));
    for (final SemanticsNode node in fields) {
      expect(_containsTextField(node), isTrue);
    }
    // The drawn label is now part of the field, so it must not be announced a
    // second time as its own node.
    expect(find.bySemanticsLabel('Email'), findsOneWidget);
    expect(find.bySemanticsLabel('Password'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('the onboarding form names each field', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      onboardingApp(ShadApp(theme: AppTheme.light(), home: const AuthGate())),
    );
    await tester.pumpAndSettle();

    final List<String> labels = find
        .byType(ShadInput)
        .evaluate()
        .map(
          (Element element) =>
              tester.getSemantics(find.byWidget(element.widget)).label,
        )
        .toList();

    expect(labels, hasLength(5));
    expect(labels[0], contains('Business name'));
    expect(labels[1], contains('First outlet'));
    expect(labels[2], contains('Your full name'));
    expect(labels[3], contains('Business key'));
    expect(labels[4], contains('Your full name'));

    handle.dispose();
  });
}
