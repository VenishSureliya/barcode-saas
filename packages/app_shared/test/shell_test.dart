import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/shell/bottom_bar.dart';
import 'package:app_shared/src/widgets/shell/sidebar.dart';
import 'package:app_shared/src/widgets/shell/top_bar.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

/// A destination, not just a word. The dashboard can mention outlets in a
/// sentence without that becoming a navigation item, so the finder stays inside
/// the tab bar.
Finder _destination(String label) =>
    find.descendant(of: find.byType(BottomBar), matching: find.text(label));

/// The phone frame is the tightest navigation there is, so it is the one that
/// proves the list really is shaped by the role rather than drawn once.
void main() {
  testWidgets('an employee has no Manage destination', (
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

    expect(_destination('Manage'), findsNothing);
    expect(_destination('Team'), findsNothing);
    expect(_destination('Outlets'), findsNothing);
    expect(_destination('Sales'), findsNothing);
    expect(_destination('Money'), findsOneWidget);
    expect(_destination('Reports'), findsNothing);
  });

  testWidgets(
    'an owner has Manage and no leftover Sales, Team or Outlets tab',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      expect(_destination('Money'), findsOneWidget);
      expect(_destination('Manage'), findsOneWidget);
      expect(_destination('Sales'), findsNothing);
      expect(_destination('Team'), findsNothing);
      expect(_destination('Outlets'), findsNothing);
    },
  );

  testWidgets('approvals show as a chip on Manage and the top bar stays quiet', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byType(BottomBar), matching: find.text('1')),
      findsOneWidget,
    );
    // The bell and the theme toggle moved out of the top bar: approvals are on
    // Manage and appearance is on the Account page.
    expect(find.byIcon(LucideIcons.bell), findsNothing);
    expect(find.byIcon(LucideIcons.moon), findsNothing);
    expect(find.byIcon(LucideIcons.sun), findsNothing);
  });

  testWidgets('the top bar names the page, the rail names the business', (
    WidgetTester tester,
  ) async {
    _desktop(tester);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    Finder inTopBar(String text) =>
        find.descendant(of: find.byType(TopBar), matching: find.text(text));

    // The page's name is where it is always visible; the business is not said
    // twice.
    expect(inTopBar('Dashboard'), findsOneWidget);
    expect(inTopBar('Sureliya Traders'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Sureliya Traders'),
      ),
      findsOneWidget,
    );

    // Opening a tab changes the name in the bar without touching the rail.
    await tester.tap(
      find.descendant(
        of: find.byType(Sidebar),
        matching: find.text('Inventory'),
      ),
    );
    await tester.pumpAndSettle();

    expect(inTopBar('Inventory'), findsOneWidget);
    expect(find.byType(Sidebar), findsOneWidget);
  });

  testWidgets('the rail leads with a larger wordmark and no logo tile', (
    WidgetTester tester,
  ) async {
    _desktop(tester);

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final Finder brand = find.descendant(
      of: find.byType(Sidebar),
      matching: find.byType(BrandMark),
    );
    expect(brand, findsOneWidget);
    expect(
      find.descendant(of: brand, matching: find.byIcon(LucideIcons.boxes)),
      findsNothing,
    );
    final Finder wordmark = find.descendant(
      of: brand,
      matching: find.text('GStock'),
    );
    expect(wordmark, findsOneWidget);
    expect(
      tester.widget<Text>(wordmark).style?.fontSize,
      greaterThanOrEqualTo(22),
    );
  });

  testWidgets('the business under the wordmark opens the switcher', (
    WidgetTester tester,
  ) async {
    _desktop(tester);
    final SemanticsHandle handle = tester.ensureSemantics();

    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    await tester.tap(
      find.bySemanticsLabel(RegExp('^Business, Sureliya Traders')),
    );
    await tester.pumpAndSettle();
    // The handle is checked at the end of the test body, so it goes before the
    // overlay is read.
    handle.dispose();

    expect(find.text('Your businesses'), findsOneWidget);
    expect(find.text('Choose where you want to work.'), findsOneWidget);
  });
}

void _desktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
