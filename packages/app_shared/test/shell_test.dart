import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

/// The phone frame is the tightest navigation there is, so it is the one that
/// proves the list really is shaped by the role rather than drawn once.
void main() {
  testWidgets('an employee has no Team or Outlets destination', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    expect(find.text('Team'), findsNothing);
    expect(find.text('Outlets'), findsNothing);
    expect(find.text('Reports'), findsOneWidget);
  });

  testWidgets('an owner has both of them', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(find.text('Team'), findsWidgets);
    expect(find.text('Outlets'), findsWidgets);
  });
}
