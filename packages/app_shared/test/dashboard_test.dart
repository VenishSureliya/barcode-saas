import 'dart:ui' show PointerDeviceKind;

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/dashboard_screen.dart';
import 'package:app_shared/src/widgets/ui/approval_row.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Records the answer an owner gives, without pretending to be a database.
class _RecordingRepository extends TenancyRepository {
  _RecordingRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<({String id, bool approve})> decisions =
      <({String id, bool approve})>[];

  @override
  Future<void> decideChange(
    String requestId, {
    required bool approve,
    String? note,
  }) async {
    decisions.add((id: requestId, approve: approve));
  }
}

ChangeRequest _proposal({String? productId}) => ChangeRequest(
  id: 'r1',
  businessId: demoBusinessId,
  kind: ChangeKind.edit,
  payload: const <String, Object?>{
    'name': 'Solstice Desk Lamp',
    'price_paise': 160000,
  },
  requestedBy: '00000000-0000-0000-0000-0000000000e1',
  requesterName: 'Asha Patel',
  status: RequestStatus.pending,
  requestedAt: DateTime(2026, 12, 7, 10),
  productId: productId,
);

/// The dashboard is mostly layout, but each layout decision carries a claim: a
/// ledger row is one sentence, a restock tile names both the shortfall and the
/// point it is short of, and an activity row names the person. These tests hold
/// the claims, not the pixels.
void main() {
  testWidgets('the dashboard leads with what the stock would earn', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    // Two outlets hold 12 lamps at ₹1,500; the keyboard has none on hand.
    expect(find.text('Stock on hand · list price'), findsOneWidget);
    expect(find.text('₹18k'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Stock on hand, ₹18,000 expected at list price, 12 items across '
        '2 outlets',
      ),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('the approvals banner opens into decisions', (
    WidgetTester tester,
  ) async {
    _tall(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      signedInApp(_app(), changes: <ChangeRequest>[_proposal()]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approve'), findsNothing);

    await tester.tap(find.textContaining('waiting for an owner'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Solstice Desk Lamp'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);

    handle.dispose();
  });

  testWidgets('an owner can approve a proposal from the dashboard', (
    WidgetTester tester,
  ) async {
    _tall(tester);
    final _RecordingRepository repo = _RecordingRepository();
    await tester.pumpWidget(
      signedInApp(
        _app(),
        changes: <ChangeRequest>[_proposal()],
        repository: repo,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('waiting for an owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    expect(repo.decisions, <({String id, bool approve})>[
      (id: 'r1', approve: true),
    ]);
    expect(find.text('Change applied'), findsOneWidget);
  });

  testWidgets('a product proposal opens the product page', (
    WidgetTester tester,
  ) async {
    _tall(tester);
    await tester.pumpWidget(
      signedInApp(_app(), changes: <ChangeRequest>[_proposal(productId: 'p2')]),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('waiting for an owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Solstice Desk Lamp'));
    await tester.pumpAndSettle();

    expect(find.text('Stock history'), findsOneWidget);
    expect(find.byIcon(LucideIcons.pencil), findsOneWidget);
  });

  testWidgets('the approvals header and row stay squircle and quiet', (
    WidgetTester tester,
  ) async {
    _tall(tester);
    await tester.pumpWidget(
      signedInApp(_app(), changes: <ChangeRequest>[_proposal(productId: 'p2')]),
    );
    await tester.pumpAndSettle();

    final Finder header = find.descendant(
      of: find.byType(DashboardScreen),
      matching: find.byWidgetPredicate(
        (Widget widget) =>
            widget is AppPressable &&
            (widget.label?.startsWith('Approvals,') ?? false),
      ),
    );
    expect(header, findsOneWidget);
    final Finder headerBoxFinder = find.descendant(
      of: header,
      matching: find.byType(AnimatedContainer),
    );
    AnimatedContainer headerBox() =>
        tester.widget<AnimatedContainer>(headerBoxFinder.first);
    expect(headerBox().decoration, isA<ShapeDecoration>());
    expect(
      (headerBox().decoration! as ShapeDecoration).shape,
      isA<RoundedSuperellipseBorder>(),
    );

    final TestGesture mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(header));
    await tester.pumpAndSettle();
    expect(
      (headerBox().decoration! as ShapeDecoration).shape,
      isA<RoundedSuperellipseBorder>(),
    );

    await tester.tap(header);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsNothing);
    expect(find.byIcon(LucideIcons.chevronRight), findsNothing);

    final Finder row = find.byType(ApprovalRow);
    expect(row, findsOneWidget);
    final Finder details = find.descendant(
      of: row,
      matching: find.byType(AnimatedContainer),
    );
    ShapeDecoration detailsBox() =>
        tester.widget<AnimatedContainer>(details.first).decoration!
            as ShapeDecoration;
    final ShapeDecoration before = detailsBox();
    await mouse.moveTo(tester.getCenter(find.text('Edit Solstice Desk Lamp')));
    await tester.pumpAndSettle();
    final ShapeDecoration after = detailsBox();
    expect(after.color, before.color);
    expect(after.color?.a, 0);
    expect(
      (after.shape as RoundedSuperellipseBorder).side.color,
      (before.shape as RoundedSuperellipseBorder).side.color,
    );
  });

  testWidgets('a join request keeps its role chip beside the name', (
    WidgetTester tester,
  ) async {
    _tall(tester);
    await tester.pumpWidget(
      signedInApp(
        _app(),
        joins: <JoinRequest>[
          JoinRequest(
            id: 'j1',
            businessId: demoBusinessId,
            userId: '00000000-0000-0000-0000-0000000000e1',
            memberName: 'Rohan Mehta',
            role: BusinessRole.employee,
            status: RequestStatus.pending,
            requestedAt: DateTime(2026, 12, 7, 9),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('waiting for an owner'));
    await tester.pumpAndSettle();

    final Rect name = tester.getRect(find.text('Rohan Mehta'));
    final Rect chip = tester.getRect(
      find.descendant(
        of: find.byType(ApprovalRow),
        matching: find.text('Employee'),
      ),
    );
    expect(chip.left - name.right, lessThan(24));
    expect((chip.center.dy - name.center.dy).abs(), lessThan(8));
  });

  testWidgets(
    'the dashboard uses the width beside the rail on a wide monitor',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      final Finder hero = find.ancestor(
        of: find.text('Stock on hand · list price'),
        matching: find.byType(AppSurface),
      );
      expect(hero, findsWidgets);
      // 1920 minus the 258 px rail and two 48 px gutters leaves about 1566 px,
      // which the old 1280 px cap threw away on the right.
      expect(tester.getRect(hero.first).width, greaterThan(1400));
    },
  );

  testWidgets('a metric tile is announced as one sentence', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('^Revenue · today, ')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Stock value, ')), findsOneWidget);

    handle.dispose();
  });

  testWidgets('a restock tile names the shortfall and its reorder point', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Basalt 65% Keyboard, reorder at 12, Out of stock'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Solstice Desk Lamp, reorder at 20, 12 left'),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('an activity row names the person who did it', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp('^Asha Patel recorded a sale, ')),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('an employee sees their own sales instead of the feed', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      signedInApp(
        _app(),
        dashboard: demoEmployeeDashboard,
        session: const Session(
          account: demoAccount,
          fullName: 'Asha Patel',
          memberships: <Membership>[
            Membership(
              businessId: demoBusinessId,
              businessName: 'Sureliya Traders',
              role: BusinessRole.employee,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your sales'), findsOneWidget);
    expect(find.text('Recent activity'), findsNothing);

    handle.dispose();
  });
}
