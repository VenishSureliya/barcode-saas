import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/manage_screen.dart';
import 'package:app_shared/src/widgets/ui/approval_row.dart';
import 'package:app_shared/src/widgets/ui/role_chip.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _teamApp() => ShadApp(
  theme: AppTheme.light(),
  home: const ManageScreen(role: BusinessRole.owner),
);

/// The Team screen inside the signed-in overrides, with a business selected so
/// key creation reaches the store instead of stopping at a null id.
Widget _signedTeam({DemoStore? store}) => ProviderScope(
  overrides: [businessIdProvider.overrideWithValue(demoBusinessId)],
  child: signedInApp(
    _teamApp(),
    store: store,
    repository: store,
    joins: const <JoinRequest>[],
    changes: const <ChangeRequest>[],
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

JoinRequest _join() => JoinRequest(
  id: 'j1',
  businessId: demoBusinessId,
  userId: '00000000-0000-0000-0000-0000000000e1',
  memberName: 'Rohan Mehta',
  role: BusinessRole.employee,
  status: RequestStatus.pending,
  requestedAt: DateTime(2026, 12, 7, 9),
);

ChangeRequest _change() => ChangeRequest(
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
  requesterName: 'Esha',
  status: RequestStatus.pending,
  requestedAt: DateTime(2026, 12, 7, 10),
);

void main() {
  testWidgets('waiting to join offers quiet tick and cross on the right', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final DemoStore store = DemoStore(joins: <JoinRequest>[_join()]);
    await tester.pumpWidget(_signedTeam(store: store));
    await tester.pumpAndSettle();

    expect(find.text('Waiting to join'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Decline'), findsNothing);
    final Finder actions = find.byType(ApprovalActions);
    expect(actions, findsOneWidget);
    expect(
      find.descendant(of: actions, matching: find.byIcon(LucideIcons.check)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: actions, matching: find.byIcon(LucideIcons.x)),
      findsOneWidget,
    );

    // The role chip sits directly beside the name, on the same line.
    final Rect name = tester.getRect(find.text('Rohan Mehta'));
    final Rect chip = tester.getRect(
      find.descendant(
        of: find.byType(RoleChip),
        matching: find.text('Employee'),
      ),
    );
    expect(chip.left - name.right, lessThan(24));
    expect((chip.center.dy - name.center.dy).abs(), lessThan(8));

    // The row fills the panel from the heading's left edge, with the actions
    // on its right edge instead of tucked under the text.
    final Rect row = tester.getRect(find.byType(ApprovalRow));
    final Rect heading = tester.getRect(find.text('Waiting to join'));
    final Rect actionsRect = tester.getRect(actions);
    expect(row.left, closeTo(heading.left, 1));
    expect(actionsRect.right, closeTo(row.right, 1));
    expect(actionsRect.left, greaterThan(name.right));

    // Two 48 px targets, sixteen pixels apart, with no resting fill.
    final Finder buttons = find.descendant(
      of: actions,
      matching: find.byType(AppPressable),
    );
    expect(buttons, findsNWidgets(2));
    final Rect first = tester.getRect(buttons.at(0));
    final Rect second = tester.getRect(buttons.at(1));
    expect(first.width, greaterThanOrEqualTo(48));
    expect(first.height, greaterThanOrEqualTo(48));
    expect(second.left - first.right, closeTo(16, 0.5));

    final Finder boxes = find.descendant(
      of: actions,
      matching: find.byType(AnimatedContainer),
    );
    for (final AnimatedContainer box in tester.widgetList<AnimatedContainer>(
      boxes,
    )) {
      final ShapeDecoration decoration = box.decoration! as ShapeDecoration;
      expect(decoration.color, isNull);
      final RoundedSuperellipseBorder shape =
          decoration.shape as RoundedSuperellipseBorder;
      expect(shape.side.color.a, 0);
    }

    // The tick is the approval, not a decoration.
    await tester.tap(
      find.descendant(of: actions, matching: find.byIcon(LucideIcons.check)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting to join'), findsNothing);
  });

  testWidgets('catalogue changes stretch from the left edge', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    await tester.pumpWidget(
      signedInApp(_teamApp(), changes: <ChangeRequest>[_change()]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Catalogue changes'), findsOneWidget);
    final Rect heading = tester.getRect(find.text('Catalogue changes'));
    final Rect row = tester.getRect(find.byType(ApprovalRow));
    expect(row.left, closeTo(heading.left, 1));

    expect(find.textContaining('Proposed by Esha ·'), findsOneWidget);
    expect(find.textContaining('Â'), findsNothing);
    expect(find.text('Approve'), findsNothing);
    expect(find.byType(ApprovalActions), findsOneWidget);
  });

  testWidgets('keys share one button style and carry the new role chip', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_signedTeam(store: store));
    await tester.pumpAndSettle();

    final Finder employeeButton = find.widgetWithText(
      ShadButton,
      'Create employee key',
    );
    final Finder ownerButton = find.widgetWithText(
      ShadButton,
      'Create co-owner key',
    );
    expect(employeeButton, findsOneWidget);
    expect(ownerButton, findsOneWidget);
    expect(
      tester.widget<ShadButton>(employeeButton).variant,
      ShadButtonVariant.outline,
    );
    expect(
      tester.widget<ShadButton>(ownerButton).variant,
      ShadButtonVariant.outline,
    );

    await tester.ensureVisible(ownerButton);
    await tester.pumpAndSettle();
    await tester.tap(ownerButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('GS-OWNER-'), findsWidgets);
    final Finder ownerChip = find.byType(RoleChip);
    expect(ownerChip, findsOneWidget);
    expect(
      find.descendant(of: ownerChip, matching: find.text('Co-owner')),
      findsOneWidget,
    );

    await tester.ensureVisible(employeeButton);
    await tester.pumpAndSettle();
    await tester.tap(employeeButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('GS-EMPLOYEE-'), findsWidgets);
    final Finder employeeChip = find.byType(RoleChip);
    expect(employeeChip, findsOneWidget);
    expect(
      find.descendant(of: employeeChip, matching: find.text('Employee')),
      findsOneWidget,
    );
  });

  testWidgets('the People table keeps Access inside a phone width', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(380, 1200));
    await tester.pumpWidget(signedInApp(_teamApp()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Access'), findsOneWidget);
    expect(find.text('Owner'), findsNWidgets(2));
    expect(tester.getRect(find.text('Access')).right, lessThanOrEqualTo(380));
    for (final Element owner in find.text('Owner').evaluate()) {
      final RenderBox box = owner.renderObject! as RenderBox;
      final Offset topRight = box.localToGlobal(box.size.topRight(Offset.zero));
      expect(topRight.dx, lessThanOrEqualTo(380));
    }
  });

  testWidgets('a generated key can be revoked from its card on a phone', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(390, 1400));
    final SemanticsHandle semantics = tester.ensureSemantics();
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_signedTeam(store: store));
    await tester.pumpAndSettle();

    final Finder ownerButton = find.widgetWithText(
      ShadButton,
      'Create co-owner key',
    );
    await tester.ensureVisible(ownerButton);
    await tester.pumpAndSettle();
    await tester.tap(ownerButton);
    await tester.pumpAndSettle();

    expect(store.keyList, hasLength(1));
    final String code = store.keyList.single.code;
    final Finder revoke = find.bySemanticsLabel('Revoke key $code');
    expect(revoke, findsOneWidget);
    final Rect rect = tester.getRect(revoke);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(390));
    expect(rect.height, greaterThanOrEqualTo(AppTheme.controlHeight));

    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();

    expect(store.keyList, isEmpty);
    expect(find.textContaining(code), findsNothing);
    expect(find.text('Key revoked'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('existing keys keep revoke controls inside a phone width', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(390, 1600));
    final SemanticsHandle semantics = tester.ensureSemantics();
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_signedTeam(store: store));
    await tester.pumpAndSettle();

    final Finder ownerButton = find.widgetWithText(
      ShadButton,
      'Create co-owner key',
    );
    await tester.ensureVisible(ownerButton);
    await tester.pumpAndSettle();
    await tester.tap(ownerButton);
    await tester.pumpAndSettle();
    final String ownerCode = store.keyList.single.code;

    final Finder employeeButton = find.widgetWithText(
      ShadButton,
      'Create employee key',
    );
    await tester.ensureVisible(employeeButton);
    await tester.pumpAndSettle();
    await tester.tap(employeeButton);
    await tester.pumpAndSettle();

    expect(store.keyList, hasLength(2));
    final String employeeCode = store.keyList.first.code;
    expect(employeeCode, isNot(ownerCode));

    // The whole row, including expiry and the action, is visible on a phone.
    final Rect expires = tester.getRect(find.text('Expires'));
    expect(expires.right, lessThanOrEqualTo(390));

    expect(find.text('Revoke'), findsNWidgets(2));
    for (final Finder finder in <Finder>[
      find.bySemanticsLabel('Revoke key $ownerCode'),
      find.bySemanticsLabel('Revoke key $employeeCode'),
    ]) {
      expect(finder, findsOneWidget);
      final Rect rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(390));
      expect(rect.height, AppTheme.controlHeight);
    }

    // Revoking the existing record leaves the freshly generated card alone.
    await tester.tap(find.bySemanticsLabel('Revoke key $ownerCode'));
    await tester.pumpAndSettle();
    expect(store.keyList, hasLength(1));
    expect(store.keyList.single.code, employeeCode);
    expect(find.text(ownerCode), findsNothing);
    expect(find.text(employeeCode), findsWidgets);

    await tester.tap(find.bySemanticsLabel('Revoke key $employeeCode'));
    await tester.pumpAndSettle();
    expect(store.keyList, isEmpty);
    expect(find.textContaining(employeeCode), findsNothing);
    semantics.dispose();
  });

  testWidgets('a new key fits a narrow screen at 200 % text', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(320, 1400));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_signedTeam(store: store));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final Finder finder in <Finder>[
      find.widgetWithText(ShadButton, 'Create employee key'),
      find.widgetWithText(ShadButton, 'Create co-owner key'),
    ]) {
      final Rect rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.height, greaterThanOrEqualTo(48));
    }

    final Finder ownerButton = find.widgetWithText(
      ShadButton,
      'Create co-owner key',
    );
    await tester.ensureVisible(ownerButton);
    await tester.pumpAndSettle();
    await tester.tap(ownerButton);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(RoleChip), findsOneWidget);
    final Finder codes = find.textContaining('GS-OWNER-');
    expect(codes, findsWidgets);
    for (int i = 0; i < codes.evaluate().length; i++) {
      final Rect rect = tester.getRect(codes.at(i));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    for (final Finder finder in <Finder>[
      find.byType(RoleChip),
      find.widgetWithText(ShadButton, 'Copy'),
      find.widgetWithText(ShadButton, 'Revoke'),
    ]) {
      expect(finder, findsOneWidget);
      final Rect rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    for (final Finder finder in <Finder>[
      find.widgetWithText(ShadButton, 'Copy'),
      find.widgetWithText(ShadButton, 'Revoke'),
    ]) {
      expect(tester.getRect(finder).height, AppTheme.controlHeight);
    }
  });
}
