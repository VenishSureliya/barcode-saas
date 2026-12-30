import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/bill_screen.dart';
import 'package:app_shared/src/widgets/inventory/barcode_scanner_page.dart';
import 'package:app_shared/src/widgets/inventory/scanner_launcher.dart';
import 'package:app_shared/src/widgets/shell/bottom_bar.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'fake_scanner_platform.dart';

const Session _employee = Session(
  account: demoAccount,
  fullName: 'Asha Patel',
  memberships: <Membership>[
    Membership(
      businessId: demoBusinessId,
      businessName: 'Sureliya Traders',
      role: BusinessRole.employee,
    ),
  ],
);

typedef _Shell = ({GoRouter router, Widget app});

/// The real router inside the real frame, with a camera that answers with
/// whatever code the test chooses. Without an override the scanner is the
/// shipped page itself, so the one-tap path is exercised for real.
_Shell _shell({
  String at = AppPath.dashboard,
  Session session = demoSession,
  String? scannedCode,
  DemoStore? store,
}) {
  final Membership member = session.memberships.first;
  final GoRouter router = buildAppRouter(
    session: session,
    member: member,
    initialLocation: at,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: session, member: member, child: child),
  );
  Future<String?> scanner(BuildContext context) async => scannedCode;

  return (
    router: router,
    app: signedInApp(
      ProviderScope(
        overrides: [
          if (scannedCode != null)
            barcodeScannerProvider.overrideWithValue(scanner),
        ],
        child: ShadApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
      session: session,
      repository: store,
      store: store,
    ),
  );
}

class _FailingLookupStore extends DemoStore {
  @override
  Future<String?> saleIdByBillNumber({
    required String businessId,
    required String billNo,
  }) async {
    throw const TenancyFailure(
      'Cannot reach the server. Check your connection and try again.',
    );
  }
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _inBar(String label) =>
    find.descendant(of: find.byType(BottomBar), matching: find.text(label));

Finder get _scanAction => find.bySemanticsLabel('Scan a barcode');

void main() {
  testWidgets('the centre scan action sits between the role destinations', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final SemanticsHandle handle = tester.ensureSemantics();

    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    for (final String label in <String>[
      'Dashboard',
      'Inventory',
      'Money',
      'Manage',
      'Scan',
    ]) {
      expect(_inBar(label), findsOneWidget, reason: label);
    }
    for (final String label in <String>[
      'Reports',
      'Sales',
      'Team',
      'Outlets',
    ]) {
      expect(_inBar(label), findsNothing, reason: label);
    }

    final Rect bar = tester.getRect(find.byType(BottomBar));
    final Rect scan = tester.getRect(_scanAction);
    expect(scan.center.dx, moreOrLessEquals(bar.center.dx, epsilon: 1));
    expect(scan.width, greaterThanOrEqualTo(48));
    expect(scan.height, greaterThanOrEqualTo(48));

    // The destinations keep their order around the middle action: Dashboard
    // and Inventory lead it; Money and Manage follow it.
    expect(tester.getCenter(_inBar('Inventory')).dx, lessThan(scan.center.dx));
    expect(tester.getCenter(_inBar('Money')).dx, greaterThan(scan.center.dx));
    expect(tester.getCenter(_inBar('Manage')).dx, greaterThan(scan.center.dx));

    // The centre action is the filled brand control, not another muted tab.
    final ShadColorScheme scheme = AppTheme.light().colorScheme;
    final Finder disc = find.descendant(
      of: _scanAction,
      matching: find.byWidgetPredicate((Widget widget) {
        if (widget is! Container) return false;
        final Decoration? decoration = widget.decoration;
        if (decoration is! ShapeDecoration) return false;
        return decoration.color == scheme.primary;
      }),
    );
    expect(disc, findsOneWidget);

    handle.dispose();
  });

  testWidgets('an employee keeps three destinations around the scan action', (
    WidgetTester tester,
  ) async {
    _phone(tester);

    await tester.pumpWidget(_shell(session: _employee).app);
    await tester.pumpAndSettle();

    expect(_inBar('Manage'), findsNothing);
    expect(_inBar('Team'), findsNothing);
    expect(_inBar('Outlets'), findsNothing);
    expect(_inBar('Sales'), findsNothing);
    expect(_inBar('Dashboard'), findsOneWidget);
    expect(_inBar('Inventory'), findsOneWidget);
    expect(_inBar('Money'), findsOneWidget);
    expect(_inBar('Scan'), findsOneWidget);
  });

  testWidgets('one tap on the centre action opens the camera scanner', (
    WidgetTester tester,
  ) async {
    _phone(tester);

    await tester.pumpWidget(_shell().app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(find.byType(BarcodeScannerPage), findsOneWidget);
    expect(find.text('Scan a barcode'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close the scanner'));
    await tester.pumpAndSettle();

    expect(find.byType(BarcodeScannerPage), findsNothing);
    expect(_scanAction, findsOneWidget);
  });

  testWidgets('a 320 px owner phone keeps all four destinations without More', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final _Shell shell = _shell();

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(_inBar('Dashboard'), findsOneWidget);
    expect(_inBar('Inventory'), findsOneWidget);
    expect(_inBar('Money'), findsOneWidget);
    expect(_inBar('Manage'), findsOneWidget);
    expect(_inBar('Scan'), findsOneWidget);
    expect(_inBar('More'), findsNothing);

    await tester.tap(_inBar('Money'));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.finance,
    );
    expect(find.text('Money home'), findsOneWidget);

    await tester.tap(_inBar('Manage'));
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.manage,
    );
    expect(find.text('Shops in this business'), findsOneWidget);
  });

  testWidgets(
    'a scan from another tab lands in the sale basket ready to sell',
    (WidgetTester tester) async {
      _phone(tester);
      final _Shell shell = _shell(scannedCode: '8901234567891');

      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      await tester.tap(_scanAction);
      await tester.pumpAndSettle();

      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.cart,
      );
      expect(find.text('Basket'), findsOneWidget);
      // The lamp's label is on the package and three are on the shelf at Main
      // Road, so the scanned line is in the basket with its shelf note.
      expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
      expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
      expect(find.text('Record sale'), findsOneWidget);
    },
  );

  testWidgets('scanning again from the cart increments the same line', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell(at: AppPath.cart, scannedCode: '8901234567891');

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();
    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);
  });

  testWidgets('a scan the shop does not know lands on the till with Add it', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell(scannedCode: '0000000000000');

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(
      find.textContaining('0000000000000 is not in the catalogue'),
      findsOneWidget,
    );
    expect(find.text('Add it'), findsOneWidget);
    expect(find.text('Nothing in the basket'), findsOneWidget);
  });

  testWidgets('a camera scan into the cart stops the camera and settles', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final FakeScannerPlatform camera = installFakeScannerPlatform();
    final _Shell shell = _shell();

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();
    expect(find.byType(BarcodeScannerPage), findsOneWidget);
    expect(camera.events, <String>['start']);

    camera.emit('8901234567891');
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.byType(BarcodeScannerPage), findsNothing);
    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
    expect(camera.events, <String>['start', 'stop', 'dispose']);
    expect(MobileScannerController.platformSessionOwner, isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'a bill barcode from the centre scan opens the bill, not the cart',
    (WidgetTester tester) async {
      _phone(tester);
      final DemoStore store = DemoStore();
      final _Shell shell = _shell(scannedCode: 'GSB011226001', store: store);

      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      await tester.tap(_scanAction);
      await tester.pumpAndSettle();

      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.bill('sale-0001'),
      );
      expect(find.byType(BillScreen), findsOneWidget);
      expect(find.text('011226001'), findsOneWidget);
      expect(find.text('Selling from'), findsNothing);
      expect(find.text('Basket'), findsNothing);
      expect(
        ProviderScope.containerOf(tester.element(find.byType(BottomBar)))
            .read(pendingSaleScansProvider),
        isEmpty,
      );

      // The bill opened from the dashboard carries that origin, so Back returns
      // there rather than to the history.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.dashboard,
      );
    },
  );

  testWidgets('a bill barcode scanned from the cart keeps Cart as its origin', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final DemoStore store = DemoStore();
    final _Shell shell = _shell(
      at: AppPath.cart,
      scannedCode: 'GSB011226001',
      store: store,
    );

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.bill('sale-0001'),
    );
    expect(find.byType(BillScreen), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(BottomBar)))
          .read(pendingSaleScansProvider),
      isEmpty,
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.cart,
    );
    expect(find.text('Basket'), findsOneWidget);
  });

  testWidgets('an unknown bill scan stays on the page with a neutral toast', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final DemoStore store = DemoStore();
    final _Shell shell = _shell(scannedCode: 'GSB999999999', store: store);

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );
    expect(find.byType(BillScreen), findsNothing);
    expect(find.text('Basket'), findsNothing);
    expect(find.text('Bill not found'), findsOneWidget);
    expect(
      find.textContaining('No bill in this business matches 999999999'),
      findsOneWidget,
    );
    expect(
      ProviderScope.containerOf(tester.element(find.byType(BottomBar)))
          .read(pendingSaleScansProvider),
      isEmpty,
    );
  });

  testWidgets('a failed bill lookup stays put and explains the failure', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _FailingLookupStore store = _FailingLookupStore();
    final _Shell shell = _shell(scannedCode: 'GSB011226001', store: store);

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    await tester.tap(_scanAction);
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );
    expect(find.byType(BillScreen), findsNothing);
    expect(find.text('Could not open that bill'), findsOneWidget);
    expect(find.textContaining('Cannot reach the server'), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.byType(BottomBar)))
          .read(pendingSaleScansProvider),
      isEmpty,
    );
  });
}
