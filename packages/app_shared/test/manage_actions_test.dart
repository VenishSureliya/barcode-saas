import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/manage_screen.dart';
import 'package:app_shared/src/widgets/ui/approval_row.dart';
import 'package:app_shared/src/widgets/ui/loading_trace.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class _GatedStore extends DemoStore {
  _GatedStore({super.joins, super.changes, this.people});

  final List<Member>? people;

  Completer<void>? keyGate;
  Completer<void>? joinGate;
  Completer<void>? changeGate;
  Completer<void>? revokeGate;
  Completer<void>? activeGate;
  bool failKey = false;
  int keyCreations = 0;
  int joinDecisions = 0;
  int changeDecisions = 0;
  int keyRevocations = 0;
  int memberUpdates = 0;

  @override
  List<Member> get teamList => people ?? super.teamList;

  @override
  Future<BusinessKey> createKey(String businessId, BusinessRole role) async {
    keyCreations++;
    final Completer<void>? gate = keyGate;
    if (gate != null) await gate.future;
    if (failKey) throw const TenancyFailure('No key today.');
    return super.createKey(businessId, role);
  }

  @override
  Future<void> decideJoin(
    String requestId, {
    required bool approve,
    String? note,
  }) async {
    joinDecisions++;
    final Completer<void>? gate = joinGate;
    if (gate != null) await gate.future;
    await super.decideJoin(requestId, approve: approve, note: note);
  }

  @override
  Future<void> decideChange(
    String requestId, {
    required bool approve,
    String? note,
  }) async {
    changeDecisions++;
    final Completer<void>? gate = changeGate;
    if (gate != null) await gate.future;
    await super.decideChange(requestId, approve: approve, note: note);
  }

  @override
  Future<void> revokeKey(String keyId) async {
    keyRevocations++;
    final Completer<void>? gate = revokeGate;
    if (gate != null) await gate.future;
    await super.revokeKey(keyId);
  }

  @override
  Future<void> setMemberActive(String membershipId, bool active) async {
    memberUpdates++;
    final Completer<void>? gate = activeGate;
    if (gate != null) await gate.future;
    await super.setMemberActive(membershipId, active);
  }
}

Widget _teamApp() => ShadApp(
  theme: AppTheme.light(),
  home: const ManageScreen(role: BusinessRole.owner),
);

Widget _signedTeam(_GatedStore store) => ProviderScope(
  overrides: <Override>[businessIdProvider.overrideWithValue(demoBusinessId)],
  child: signedInApp(_teamApp(), store: store, repository: store),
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

Member _employee() => Member(
  membershipId: 'm2',
  userId: '00000000-0000-0000-0000-0000000000e2',
  fullName: 'Asha Patel',
  role: BusinessRole.employee,
  active: true,
  joinedAt: DateTime(2026, 12, 2),
);

void main() {
  testWidgets('double-tapping approve decides once and disables the pair', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore(joins: <JoinRequest>[_join()]);
    store.joinGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder check = find.descendant(
      of: find.byType(ApprovalActions),
      matching: find.byIcon(LucideIcons.check),
    );
    await tester.tap(check);
    await tester.tap(check, warnIfMissed: false);
    await tester.pump();

    expect(store.joinDecisions, 1);
    expect(find.byType(BusyDots), findsOneWidget);
    final List<AppPressable> actions = tester
        .widgetList<AppPressable>(
          find.descendant(
            of: find.byType(ApprovalActions),
            matching: find.byType(AppPressable),
          ),
        )
        .toList();
    expect(actions, hasLength(2));
    expect(actions.every((AppPressable action) => !action.enabled), isTrue);

    await tester.tap(check, warnIfMissed: false);
    await tester.pump();
    expect(store.joinDecisions, 1);

    store.joinGate!.complete();
    await tester.pumpAndSettle();

    expect(store.joinDecisions, 1);
    expect(find.byType(ApprovalActions), findsNothing);
    expect(find.text('Approved'), findsOneWidget);
  });

  testWidgets('double-tapping a catalogue decision decides once', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore(changes: <ChangeRequest>[_change()]);
    store.changeGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder check = find.descendant(
      of: find.byType(ApprovalActions),
      matching: find.byIcon(LucideIcons.check),
    );
    await tester.tap(check);
    await tester.tap(check, warnIfMissed: false);
    await tester.pump();

    expect(store.changeDecisions, 1);
    expect(find.byType(BusyDots), findsOneWidget);
    final AppPressable approve = tester.widget<AppPressable>(
      find
          .descendant(
            of: find.byType(ApprovalActions),
            matching: find.byType(AppPressable),
          )
          .first,
    );
    expect(approve.enabled, isFalse);

    await tester.tap(check, warnIfMissed: false);
    await tester.pump();
    expect(store.changeDecisions, 1);

    store.changeGate!.complete();
    await tester.pumpAndSettle();

    expect(store.changeDecisions, 1);
    expect(find.byType(ApprovalActions), findsNothing);
    expect(find.text('Change applied'), findsOneWidget);
  });

  testWidgets('double-tapping create key makes one key and shows busy state', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore();
    store.keyGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder createOwner = find.widgetWithText(
      ShadButton,
      'Create co-owner key',
    );
    await tester.ensureVisible(createOwner);
    await tester.pumpAndSettle();
    await tester.tap(createOwner);
    await tester.tap(createOwner, warnIfMissed: false);
    await tester.pump();

    expect(store.keyCreations, 1);
    expect(find.byType(BusyDots), findsOneWidget);
    expect(find.text('Creating key…'), findsOneWidget);
    final ShadButton busyButton = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Creating key…'),
    );
    expect(busyButton.enabled, isFalse);
    final ShadButton otherButton = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Create employee key'),
    );
    expect(otherButton.enabled, isFalse);

    await tester.tap(
      find.widgetWithText(ShadButton, 'Creating key…'),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(store.keyCreations, 1);

    store.keyGate!.complete();
    await tester.pumpAndSettle();

    expect(store.keyCreations, 1);
    expect(find.textContaining('GS-OWNER-'), findsWidgets);
    expect(find.byType(BusyDots), findsNothing);
    expect(
      tester
          .widget<ShadButton>(
            find.widgetWithText(ShadButton, 'Create employee key'),
          )
          .enabled,
      isTrue,
    );
    expect(
      tester
          .widget<ShadButton>(
            find.widgetWithText(ShadButton, 'Create co-owner key'),
          )
          .enabled,
      isTrue,
    );
  });

  testWidgets('a failed key creation re-enables both key buttons', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore()..failKey = true;
    store.keyGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder createEmployee = find.widgetWithText(
      ShadButton,
      'Create employee key',
    );
    await tester.ensureVisible(createEmployee);
    await tester.pumpAndSettle();
    await tester.tap(createEmployee);
    await tester.tap(createEmployee, warnIfMissed: false);
    await tester.pump();
    expect(store.keyCreations, 1);

    store.keyGate!.complete();
    await tester.pumpAndSettle();

    expect(store.keyCreations, 1);
    expect(find.text('The key was not created'), findsOneWidget);
    expect(find.text('No key today.'), findsOneWidget);
    expect(find.byType(BusyDots), findsNothing);
    expect(
      tester
          .widget<ShadButton>(
            find.widgetWithText(ShadButton, 'Create employee key'),
          )
          .enabled,
      isTrue,
    );
    expect(
      tester
          .widget<ShadButton>(
            find.widgetWithText(ShadButton, 'Create co-owner key'),
          )
          .enabled,
      isTrue,
    );
  });

  testWidgets('double-tapping revoke revokes the key once', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore();
    final BusinessKey key = await store.createKey(
      demoBusinessId,
      BusinessRole.employee,
    );
    store.keyCreations = 0;
    store.revokeGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder revoke = find.bySemanticsLabel('Revoke key ${key.code}');
    await tester.ensureVisible(revoke);
    await tester.pumpAndSettle();
    await tester.tap(revoke);
    await tester.tap(revoke, warnIfMissed: false);
    await tester.pump();

    expect(store.keyRevocations, 1);
    expect(find.text('Revoking…'), findsOneWidget);
    expect(find.byType(BusyDots), findsOneWidget);
    final ShadButton button = tester.widget<ShadButton>(
      find.descendant(of: revoke, matching: find.byType(ShadButton)),
    );
    expect(button.onPressed, isNull);

    store.revokeGate!.complete();
    await tester.pumpAndSettle();

    expect(store.keyRevocations, 1);
    expect(store.keyList, isEmpty);
    expect(find.textContaining(key.code), findsNothing);
    expect(find.text('Key revoked'), findsOneWidget);
  });

  testWidgets('double-tapping the access switch updates access once', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    final _GatedStore store = _GatedStore(
      people: <Member>[demoTeam.first, _employee()],
    );
    store.activeGate = Completer<void>();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder toggle = find.byType(ShadSwitch);
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.tap(toggle, warnIfMissed: false);
    await tester.pump();

    expect(store.memberUpdates, 1);
    expect(tester.widget<ShadSwitch>(toggle).onChanged, isNull);
    expect(tester.widget<ShadSwitch>(toggle).enabled, isFalse);

    await tester.tap(toggle, warnIfMissed: false);
    await tester.pump();
    expect(store.memberUpdates, 1);

    store.activeGate!.complete();
    await tester.pumpAndSettle();

    expect(store.memberUpdates, 1);
    expect(tester.widget<ShadSwitch>(toggle).onChanged, isNotNull);
    expect(tester.widget<ShadSwitch>(toggle).enabled, isTrue);
  });

  testWidgets('copying a key confirms success with a toast', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final _GatedStore store = _GatedStore();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder create = find.widgetWithText(
      ShadButton,
      'Create employee key',
    );
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();
    final String code = store.keyList.single.code;

    await tester.tap(find.widgetWithText(ShadButton, 'Copy'));
    await tester.pumpAndSettle();

    expect(copied, code);
    expect(find.text('Key copied'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
  });

  testWidgets('a failed copy reports an error toast', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1100, 1600));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard', message: 'denied');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final _GatedStore store = _GatedStore();
    await tester.pumpWidget(_signedTeam(store));
    await tester.pumpAndSettle();

    final Finder create = find.widgetWithText(
      ShadButton,
      'Create employee key',
    );
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ShadButton, 'Copy'));
    await tester.pumpAndSettle();

    expect(find.text('The key was not copied'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
  });

  testWidgets('Manage points owners to the Money customer and supplier lists', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    await tester.pumpWidget(routedApp(AppPath.manage, store: DemoStore()));
    await tester.pumpAndSettle();

    expect(find.text('Customers & suppliers are in Money:'), findsOneWidget);
    expect(find.text('Customers & udhaar'), findsOneWidget);
    expect(find.text('Suppliers & bills'), findsOneWidget);

    await tester.ensureVisible(find.text('Customers & udhaar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customers & udhaar'));
    await tester.pumpAndSettle();
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
  });
}
