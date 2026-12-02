import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/dashboard_screen.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/screens/outlets_screen.dart';
import 'package:app_shared/src/screens/reports_screen.dart';
import 'package:app_shared/src/screens/sales_screen.dart';
import 'package:app_shared/src/screens/team_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Every rounded box that is still painted as a quarter-circle rectangle.
Iterable<BoxDecoration> _roundedBoxes(WidgetTester tester) sync* {
  for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
    find.byType(DecoratedBox),
  )) {
    final Decoration decoration = box.decoration;
    if (decoration is BoxDecoration &&
        decoration.shape == BoxShape.rectangle &&
        decoration.borderRadius != null &&
        decoration.borderRadius != BorderRadius.zero) {
      yield decoration;
    }
  }
}

bool _hasSquircle(WidgetTester tester) {
  for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
    find.byType(DecoratedBox),
  )) {
    if (box.decoration case final ShapeDecoration decoration
        when decoration.shape is RoundedSuperellipseBorder) {
      return true;
    }
  }
  return false;
}

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

/// The screens on their own, so the test never has to guess which control on a
/// page happens to carry a destination's label.
final Map<String, Widget> _screens = <String, Widget>{
  'Dashboard': const DashboardScreen(),
  'Sales': const SalesScreen(),
  'Inventory': const InventoryScreen(),
  'Reports': const ReportsScreen(),
  'Team': const TeamScreen(),
  'Outlets': OutletsScreen(role: BusinessRole.owner),
};

const List<Size> _frames = <Size>[Size(390, 844), Size(1440, 900)];

void _useFrame(WidgetTester tester, Size frame) {
  tester.view.physicalSize = frame;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('the dashboard has no rounded-rectangle corners left', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(_hasSquircle(tester), isTrue);
    expect(_roundedBoxes(tester), isEmpty);
  });

  for (final Size frame in _frames) {
    final String size = '${frame.width.toInt()}x${frame.height.toInt()}';

    for (final MapEntry<String, Widget> entry in _screens.entries) {
      testWidgets('${entry.key} is squircle at $size', (
        WidgetTester tester,
      ) async {
        _useFrame(tester, frame);

        await tester.pumpWidget(
          signedInApp(ShadApp(theme: AppTheme.light(), home: entry.value)),
        );
        await tester.pumpAndSettle();

        expect(_hasSquircle(tester), isTrue);
        expect(
          _roundedBoxes(tester),
          isEmpty,
          reason: '${entry.key} still paints a rounded rectangle',
        );
      });
    }

    testWidgets('every screen is squircle in the dark theme at $size', (
      WidgetTester tester,
    ) async {
      _useFrame(tester, frame);

      for (final MapEntry<String, Widget> entry in _screens.entries) {
        await tester.pumpWidget(
          signedInApp(ShadApp(theme: AppTheme.dark(), home: entry.value)),
        );
        await tester.pumpAndSettle();

        expect(
          _roundedBoxes(tester),
          isEmpty,
          reason:
              '${entry.key} still paints a rounded rectangle in the dark '
              'theme',
        );
      }
    });

    testWidgets('the account dialog is squircle at $size', (
      WidgetTester tester,
    ) async {
      _useFrame(tester, frame);

      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel(RegExp('^Account, ')).first);
      await tester.pumpAndSettle();
      handle.dispose();

      expect(find.text('Your account'), findsOneWidget);
      expect(_hasSquircle(tester), isTrue);
      expect(_roundedBoxes(tester), isEmpty);
    });

    testWidgets('the product dialog is squircle at $size', (
      WidgetTester tester,
    ) async {
      _useFrame(tester, frame);

      await tester.pumpWidget(
        signedInApp(
          ShadApp(theme: AppTheme.light(), home: const InventoryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add product'));
      await tester.pumpAndSettle();

      expect(find.text('Add a product'), findsOneWidget);
      expect(_hasSquircle(tester), isTrue);
      expect(_roundedBoxes(tester), isEmpty);
    });

    testWidgets('the confirmation dialog is squircle at $size', (
      WidgetTester tester,
    ) async {
      _useFrame(tester, frame);

      // The whole shell, because the leave flow reads the current business,
      // which the shell selects.
      await tester.pumpWidget(signedInApp(_app()));
      await tester.pumpAndSettle();

      // The Team heading and the dashboard's request banner both say "Team",
      // so the destination is reached through its icon instead.
      await tester.ensureVisible(find.byIcon(LucideIcons.users).first);
      await tester.tap(find.byIcon(LucideIcons.users).first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Delete business'));
      await tester.tap(find.text('Delete business'));
      await tester.pumpAndSettle();

      expect(find.text('Delete this business?'), findsOneWidget);
      expect(_hasSquircle(tester), isTrue);
      expect(_roundedBoxes(tester), isEmpty);
    });
  }

  testWidgets('a dialog is a squircle surface', (WidgetTester tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (BuildContext context) => ShadButton(
            onPressed: () => showShadDialog<void>(
              context: context,
              builder: (BuildContext context) => const AppDialog(
                title: Text('Remove this person?'),
                description: Text('They lose access right away.'),
                child: Text('Body'),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Remove this person?'), findsOneWidget);
    expect(_hasSquircle(tester), isTrue);
    expect(_roundedBoxes(tester), isEmpty);
  });

  testWidgets('a toast is a squircle surface', (WidgetTester tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (BuildContext context) => ShadButton(
            onPressed: () => showAppToast(
              context,
              title: 'Saved',
              description: 'The outlet is open.',
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();

    expect(find.text('Saved'), findsOneWidget);
    expect(_hasSquircle(tester), isTrue);
    expect(_roundedBoxes(tester), isEmpty);
  });
}
