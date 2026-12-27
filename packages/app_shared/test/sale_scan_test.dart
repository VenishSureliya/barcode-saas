import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/bill_screen.dart';
import 'package:app_shared/src/widgets/sales/bill_barcode_block.dart';
import 'package:app_shared/src/widgets/sales/bill_scan_code.dart';
import 'package:app_shared/src/widgets/sales/sale_scan_resolver.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

typedef _Shell = ({GoRouter router, Widget app});

_Shell _shell({String at = AppPath.dashboard, DemoStore? store}) {
  final DemoStore repository = store ?? DemoStore();
  final GoRouter router = buildAppRouter(
    session: demoSession,
    member: demoMember,
    initialLocation: at,
    chrome: (BuildContext context, Widget child) =>
        AppChrome(session: demoSession, member: demoMember, child: child),
  );
  return (
    router: router,
    app: signedInApp(
      ShadApp.router(theme: AppTheme.light(), routerConfig: router),
      repository: repository,
      store: repository,
    ),
  );
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _GatedStore extends DemoStore {
  final Completer<String?> answer = Completer<String?>();
  int calls = 0;

  @override
  Future<String?> saleIdByBillNumber({
    required String businessId,
    required String billNo,
  }) {
    calls++;
    return answer.future;
  }
}

void main() {
  group('bill lookup input', () {
    test('accepts typed, spaced, hyphenated and GSB-prefixed numbers', () {
      expect(parseBillNumberInput('261226001'), '261226001');
      expect(parseBillNumberInput(' 261-226-001 '), '261226001');
      expect(parseBillNumberInput('GSB261226001'), '261226001');
      expect(parseBillNumberInput('gsb 261-226-001'), '261226001');
      expect(parseBillNumberInput('GSB 2612 26001'), '261226001');
    });

    test('rejects empty, short and non-numeric input', () {
      expect(parseBillNumberInput(''), isNull);
      expect(parseBillNumberInput('12345'), isNull);
      expect(parseBillNumberInput('GSB'), isNull);
      expect(parseBillNumberInput('abc123456'), isNull);
      expect(parseBillNumberInput('GSB1234'), isNull);
    });
  });

  group('bill barcode code', () {
    test('encodes GSB plus bill number, falling back to the short sale id', () {
      expect(billScanCode('sale-0001', '011226001'), 'GSB011226001');
      expect(billScanCode('sale-0001', ' 011-226-001 '), 'GSB011226001');
      expect(
        billScanCode('abcdef1234567890', null),
        shortSaleId('abcdef1234567890'),
      );
      expect(billScanCode('abcdef1234567890', '  '), 'abcdef12');
      expect(
        billBarcodeCaption('011226001'),
        'Bill 011226001 · Scan this code with GStock to open this bill.',
      );
    });
  });

  testWidgets(
    'the in-app bill barcode block names a legacy reference and keeps copy',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ShadApp(
          theme: AppTheme.light(),
          home: const Center(
            child: SingleChildScrollView(
              child: BillBarcodeBlock(
                saleId: 'abcdef1234567890',
                billNo: null,
                reference: 'abcdef12',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('abcdef12'), findsOneWidget);
      expect(
        find.text(
          'Bill abcdef12 · Scan this code with GStock to open this bill.',
        ),
        findsOneWidget,
      );
      expect(find.text('Copy bill number'), findsOneWidget);
    },
  );

  testWidgets(
    'a hardware bill scan on any screen opens its bill with that origin',
    (WidgetTester tester) async {
      _phone(tester);
      final DemoStore store = DemoStore();
      final _Shell shell = _shell(at: AppPath.reports, store: store);

      await tester.pumpWidget(shell.app);
      await tester.pumpAndSettle();

      ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
          .read(scanServiceProvider)
          .reportGunScan('GSB301126001');
      await tester.pumpAndSettle();

      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.bill('sale-0002'),
      );
      expect(find.byType(BillScreen), findsOneWidget);
      expect(find.text('301126001'), findsOneWidget);
      expect(find.text('Rohan Mehta'), findsOneWidget);
      expect(find.text('Partially paid'), findsOneWidget);
      expect(find.text('Due'), findsOneWidget);
      expect(find.text('₹750'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        shell.router.routerDelegate.currentConfiguration.uri.path,
        AppPath.reports,
      );
    },
  );

  testWidgets('a camera bill scan is handled by the same shell listener', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell(store: DemoStore());

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
        .read(scanServiceProvider)
        .reportCameraScan('GSB011226001');
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.bill('sale-0001'),
    );
    expect(find.byType(BillScreen), findsOneWidget);
  });

  testWidgets('an ordinary product scan is ignored by the shell listener', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell(store: DemoStore());

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
        .read(scanServiceProvider)
        .reportGunScan('8901234567891');
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );
    expect(find.byType(BillScreen), findsNothing);
  });

  testWidgets('a cancelled bill opens normally from a sale scan', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final DemoStore store = DemoStore();
    await store.cancelSale('sale-0001');
    final _Shell shell = _shell(store: store);

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
        .read(scanServiceProvider)
        .reportGunScan('GSB011226001');
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.bill('sale-0001'),
    );
    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(
      find.text('This sale was cancelled. No payment is due.'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Cancel sale'), findsNothing);
  });

  testWidgets('an unknown bill scan shows a neutral toast and stays put', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _Shell shell = _shell(at: AppPath.inventory, store: DemoStore());

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    ProviderScope.containerOf(tester.element(find.byType(AppChrome)))
        .read(scanServiceProvider)
        .reportGunScan('GSB999999999');
    await tester.pumpAndSettle();

    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.inventory,
    );
    expect(find.byType(BillScreen), findsNothing);
    expect(find.text('Bill not found'), findsOneWidget);
    expect(
      find.textContaining('No bill in this business matches 999999999'),
      findsOneWidget,
    );
  });

  testWidgets('a repeated sale scan in flight is only looked up once', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    final _GatedStore store = _GatedStore();
    final _Shell shell = _shell(store: store);

    await tester.pumpWidget(shell.app);
    await tester.pumpAndSettle();

    final ScanServiceController scans = ProviderScope.containerOf(
      tester.element(find.byType(AppChrome)),
    ).read(scanServiceProvider);
    scans.reportGunScan('GSB011226001');
    // Same bill number with different noise: two stream events, one lookup.
    scans.reportGunScan('gsb-011226001');
    await tester.pump();
    expect(store.calls, 1);
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.dashboard,
    );

    store.answer.complete('sale-0001');
    await tester.pumpAndSettle();

    expect(store.calls, 1);
    expect(
      shell.router.routerDelegate.currentConfiguration.uri.path,
      AppPath.bill('sale-0001'),
    );
  });
}
