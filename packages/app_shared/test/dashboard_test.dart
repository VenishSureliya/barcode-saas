import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

/// The dashboard is mostly layout, but each layout decision carries a claim: a
/// ledger row is one sentence, a restock tile names both the shortfall and the
/// point it is short of, and an activity row names the person. These tests hold
/// the claims, not the pixels.
void main() {
  testWidgets('a ledger row is announced as one sentence', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp('^Stock value, ')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('^Below reorder point, 2, ')),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('a restock tile names the shortfall and its reorder point', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Basalt 65% Keyboard, EL-3392, reorder at 12, Out of stock',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Solstice Desk Lamp, HK-1180, reorder at 20, 12 left',
      ),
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
