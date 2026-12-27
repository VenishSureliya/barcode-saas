import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

class _GatedAuthRepository extends AuthRepository {
  _GatedAuthRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  Completer<String>? createGate;
  Completer<JoinOutcome>? redeemGate;

  @override
  Future<String> createBusiness({
    required String businessName,
    required String ownerName,
    String? firstOutlet,
  }) {
    final Completer<String>? gate = createGate;
    return gate == null ? Future<String>.value('b1') : gate.future;
  }

  @override
  Future<JoinOutcome> redeemKey({required String code, required String name}) {
    final Completer<JoinOutcome>? gate = redeemGate;
    return gate == null
        ? Future<JoinOutcome>.value(
            const JoinOutcome(
              requestId: 'r1',
              businessId: 'b2',
              businessName: 'Corner Store',
              role: BusinessRole.employee,
            ),
          )
        : gate.future;
  }
}

const Session _session = Session(
  account: Account(
    id: '00000000-0000-0000-0000-0000000000a2',
    email: 'new@shop.test',
  ),
  fullName: 'New Person',
  memberships: <Membership>[],
);

Widget _app(_GatedAuthRepository repo) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(repo),
    myJoinRequestsProvider.overrideWith(
      (Ref ref) async => const <JoinRequest>[],
    ),
    sessionProvider.overrideWith((Ref ref) async => _session),
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: const OnboardingScreen(session: _session),
  ),
);

void _size(WidgetTester tester) {
  tester.view.physicalSize = const Size(1100, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('labels stay above every field and examples move inside', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_GatedAuthRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Business name'), findsOneWidget);
    expect(find.text('First outlet (optional)'), findsOneWidget);
    expect(find.text('Business key'), findsOneWidget);
    expect(find.text('Your full name'), findsNWidgets(2));

    expect(find.text('e.g. Shree Ganesh Traders'), findsOneWidget);
    expect(find.text('e.g. Main Road'), findsOneWidget);
    expect(find.text('e.g. GS-OWNER-123'), findsOneWidget);

    // The full name starts with the session's name, so its example appears
    // only when the field is cleared; the visible label stays either way.
    expect(find.text('e.g. Asha Patel'), findsNothing);
    await tester.enterText(find.byType(ShadInput).at(2), '');
    await tester.pump();
    expect(find.text('e.g. Asha Patel'), findsOneWidget);
    await tester.enterText(find.byType(ShadInput).at(4), '');
    await tester.pump();
    expect(find.text('e.g. Asha Patel'), findsNWidgets(2));
    expect(find.text('Your full name'), findsNWidgets(2));

    // Each control speaks its label once; the drawn label is not repeated.
    expect(find.bySemanticsLabel('Business name'), findsOneWidget);
    expect(find.bySemanticsLabel('First outlet (optional)'), findsOneWidget);
    expect(find.bySemanticsLabel('Business key'), findsOneWidget);
    expect(find.bySemanticsLabel('Your full name'), findsNWidgets(2));

    await tester.enterText(find.byType(ShadInput).at(0), 'Sureliya Traders');
    await tester.pump();
    expect(find.text('Business name'), findsOneWidget);
    expect(find.text('e.g. Shree Ganesh Traders'), findsNothing);
    expect(find.text('Sureliya Traders'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('opening a business shows a present-participle busy label', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final _GatedAuthRepository repo = _GatedAuthRepository();
    final Completer<String> gate = Completer<String>();
    repo.createGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).at(0), 'Sureliya Traders');
    await tester.pump();
    await tester.tap(find.text('Open business'));
    await tester.pump();

    expect(find.text('Opening business…'), findsOneWidget);
    expect(
      tester
          .widget<ShadButton>(
            find.ancestor(
              of: find.text('Opening business…'),
              matching: find.byType(ShadButton),
            ),
          )
          .enabled,
      isFalse,
    );

    gate.complete('b1');
    await tester.pumpAndSettle();
    expect(find.text('Opening business…'), findsNothing);
    expect(find.text('Open business'), findsOneWidget);
  });

  testWidgets('redeeming a key shows a present-participle busy label', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final _GatedAuthRepository repo = _GatedAuthRepository();
    final Completer<JoinOutcome> gate = Completer<JoinOutcome>();
    repo.redeemGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).at(3), 'GS-EMPLOYEE-1');
    await tester.pump();
    await tester.tap(find.text('Redeem key'));
    await tester.pump();

    expect(find.text('Redeeming key…'), findsOneWidget);
    expect(
      tester
          .widget<ShadButton>(
            find.ancestor(
              of: find.text('Redeeming key…'),
              matching: find.byType(ShadButton),
            ),
          )
          .enabled,
      isFalse,
    );

    gate.complete(
      const JoinOutcome(
        requestId: 'r1',
        businessId: 'b2',
        businessName: 'Corner Store',
        role: BusinessRole.employee,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Redeeming key…'), findsNothing);
    expect(
      find.textContaining('Key accepted for Corner Store'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ShadButton>(find.widgetWithText(ShadButton, 'Redeem key'))
          .enabled,
      isTrue,
    );
  });
}
