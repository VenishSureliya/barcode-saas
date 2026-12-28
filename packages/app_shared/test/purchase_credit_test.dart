import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _Movement = ({String kind, double qty, String outlet, String? note});

typedef _PurchaseCall = ({
  String businessId,
  String supplierId,
  List<PurchaseLineDraft> lines,
  String? invoiceNo,
  DateTime? dueDate,
  int adjustmentPaise,
  int paidNowPaise,
  String paymentMethod,
  String? note,
  String? clientRequestId,
});

typedef _SupplierCall = ({
  String businessId,
  String name,
  String? phone,
  String? email,
  String? address,
});

final List<SupplierBalance> _suppliers = <SupplierBalance>[
  const SupplierBalance(
    id: 'sup-1',
    businessId: demoBusinessId,
    name: 'Sharma Traders',
    phone: '9820011223',
    active: true,
    outstandingPaise: 0,
    billCount: 0,
  ),
  const SupplierBalance(
    id: 'sup-2',
    businessId: demoBusinessId,
    name: 'Kesar Distributors',
    phone: '9833044556',
    active: true,
    outstandingPaise: 0,
    billCount: 0,
  ),
  const SupplierBalance(
    id: 'sup-3',
    businessId: demoBusinessId,
    name: 'Closed Supplier',
    phone: '9000000000',
    active: false,
    outstandingPaise: 0,
    billCount: 0,
  ),
];

class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<_Movement> movements = <_Movement>[];
  final List<_PurchaseCall> purchases = <_PurchaseCall>[];
  final List<String?> purchaseRequestIds = <String?>[];
  final List<_SupplierCall> createdSuppliers = <_SupplierCall>[];
  Object? nextPurchaseError;
  Object? nextSupplierError;
  Completer<void>? purchaseGate;
  Completer<void>? supplierGate;

  @override
  Future<void> recordStock({
    required String businessId,
    required String outletId,
    required String productId,
    required String kind,
    required double qty,
    int? costPaise,
    String? note,
  }) async {
    movements.add((kind: kind, qty: qty, outlet: outletId, note: note));
  }

  @override
  Future<void> transferStock({
    required String productId,
    required String fromOutlet,
    required String toOutlet,
    required double qty,
    String? note,
  }) async {}

  @override
  Future<List<SupplierBalance>> suppliers(String businessId) async =>
      _suppliers;

  @override
  Future<String> createSupplier({
    required String businessId,
    required String name,
    String? phone,
    String? email,
    String? address,
  }) async {
    final Completer<void>? gate = supplierGate;
    if (gate != null) await gate.future;
    final Object? failure = nextSupplierError;
    if (failure != null) {
      nextSupplierError = null;
      throw failure;
    }
    createdSuppliers.add((
      businessId: businessId,
      name: name,
      phone: phone,
      email: email,
      address: address,
    ));
    return 'sup-new';
  }

  @override
  Future<String> recordPurchase({
    required String businessId,
    required String supplierId,
    required List<PurchaseLineDraft> lines,
    String? invoiceNo,
    DateTime? purchasedAt,
    DateTime? dueDate,
    int adjustmentPaise = 0,
    int paidNowPaise = 0,
    String paymentMethod = 'cash',
    String? note,
    String? clientRequestId,
  }) async {
    final Completer<void>? gate = purchaseGate;
    if (gate != null) await gate.future;
    purchaseRequestIds.add(clientRequestId);
    final Object? failure = nextPurchaseError;
    if (failure != null) {
      nextPurchaseError = null;
      throw failure;
    }
    purchases.add((
      businessId: businessId,
      supplierId: supplierId,
      lines: lines,
      invoiceNo: invoiceNo,
      dueDate: dueDate,
      adjustmentPaise: adjustmentPaise,
      paidNowPaise: paidNowPaise,
      paymentMethod: paymentMethod,
      note: note,
      clientRequestId: clientRequestId,
    ));
    return 'pur-new';
  }
}

Widget _stockApp(
  _FakeRepository repo, {
  BusinessRole role = BusinessRole.owner,
  List<SupplierBalance> suppliers = const <SupplierBalance>[],
}) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(role),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
    stockMovementsProvider.overrideWith(
      (Ref ref, String productId) async => const <StockMovement>[],
    ),
    supplierBalancesProvider.overrideWith(
      (Ref ref) async => suppliers.isEmpty ? _suppliers : suppliers,
    ),
  ],
  child: ShadApp.router(
    theme: AppTheme.light(),
    routerConfig: buildAppRouter(
      session: demoSession,
      member: demoSession.memberships.first,
      initialLocation: AppPath.productStock(demoProducts[1].id),
      chrome: (BuildContext context, Widget child) => child,
    ),
  ),
);

void _sized(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _open(WidgetTester tester, _FakeRepository repo) async {
  await tester.pumpWidget(_stockApp(repo));
  await tester.pumpAndSettle();
}

Future<void> _chooseOutlet(WidgetTester tester) async {
  final Finder outlet = find.descendant(
    of: find.byKey(const Key('stock-at')),
    matching: find.text('Main Road'),
  );
  await tester.ensureVisible(outlet);
  await tester.pumpAndSettle();
  await tester.tap(outlet);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final Finder field = find.byKey(key);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final Finder target = find.text(text);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openPicker(WidgetTester tester) async {
  final Finder choose = find.byKey(const Key('supplier-choose'));
  await tester.ensureVisible(choose);
  await tester.pumpAndSettle();
  await tester.tap(choose);
  await tester.pumpAndSettle();
}

Future<void> _selectSupplier(WidgetTester tester, String name) async {
  await _openPicker(tester);
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  final Finder save = find.byKey(const Key('stock-save'));
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

Future<void> _fillPurchaseBasics(
  WidgetTester tester, {
  String qty = '10',
  String cost = '200',
}) async {
  await _chooseOutlet(tester);
  await _selectSupplier(tester, 'Sharma Traders');
  await _enter(tester, const Key('stock-qty'), qty);
  await _enter(tester, const Key('purchase-unit-cost'), cost);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('the picker lists active suppliers, searches and selects one', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);

    await _openPicker(tester);
    expect(find.text('Choose a supplier'), findsOneWidget);
    expect(find.text('Sharma Traders'), findsOneWidget);
    expect(find.text('9820011223'), findsOneWidget);
    expect(find.text('Kesar Distributors'), findsOneWidget);
    expect(find.text('Closed Supplier'), findsNothing);
    expect(find.text('Add supplier'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('supplier-search')), 'kesar');
    await tester.pumpAndSettle();
    expect(find.text('Kesar Distributors'), findsOneWidget);
    expect(find.text('Sharma Traders'), findsNothing);

    await tester.enterText(find.byKey(const Key('supplier-search')), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No suppliers match "zzz".'), findsOneWidget);
    await _tapText(tester, 'Clear search');
    expect(find.text('Sharma Traders'), findsOneWidget);

    await tester.tap(find.text('Sharma Traders'));
    await tester.pumpAndSettle();

    expect(find.text('Choose supplier'), findsNothing);
    expect(find.text('Supplier bill'), findsOneWidget);
    expect(find.byKey(const Key('supplier-choose')), findsOneWidget);
  });

  testWidgets('paid now records a fully paid purchase against the supplier', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);

    await _enter(tester, const Key('purchase-bill-number'), 'MW-2041');
    await _enter(tester, const Key('purchase-due-date'), '10/01/2027');
    await _enter(tester, const Key('stock-note'), 'Restocked from supplier');

    expect(find.text('Bill total ₹2,000 for 10 pc'), findsOneWidget);
    expect(find.text('Paying now ₹2,000 · On credit ₹0'), findsOneWidget);
    expect(find.text('Supplier bill'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);
    expect(find.text('Method'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);

    await _save(tester);

    expect(repo.movements, isEmpty);
    expect(repo.purchases, hasLength(1));
    final _PurchaseCall call = repo.purchases.single;
    expect(call.businessId, demoBusinessId);
    expect(call.supplierId, 'sup-1');
    expect(call.lines, hasLength(1));
    expect(call.lines.single.productId, demoProducts[1].id);
    expect(call.lines.single.outletId, demoOutletId);
    expect(call.lines.single.qty, 10);
    expect(call.lines.single.unitCostPaise, 20000);
    expect(call.invoiceNo, 'MW-2041');
    expect(call.dueDate, DateTime(2027, 1, 10));
    expect(call.adjustmentPaise, 0);
    expect(call.paidNowPaise, 200000);
    expect(call.paymentMethod, 'cash');
    expect(call.note, 'Restocked from supplier');
    expect(call.clientRequestId, isNotNull);
    expect(find.text('Purchase recorded'), findsOneWidget);
    expect(find.text('Paid ₹2,000 to Sharma Traders'), findsOneWidget);
  });

  testWidgets(
    'partly paid records the amount paid now and keeps the rest due',
    (WidgetTester tester) async {
      _sized(tester, const Size(1000, 1800));
      final _FakeRepository repo = _FakeRepository();
      await _open(tester, repo);
      await _fillPurchaseBasics(tester);

      await _tapText(tester, 'Partly paid');
      expect(find.byKey(const Key('purchase-paid-now')), findsOneWidget);
      expect(find.text('Paid now'), findsWidgets);

      await _enter(tester, const Key('purchase-paid-now'), '500');
      await _tapText(tester, 'UPI');

      expect(find.text('Paying now ₹500 · On credit ₹1,500'), findsOneWidget);

      await _save(tester);

      expect(repo.purchases, hasLength(1));
      final _PurchaseCall call = repo.purchases.single;
      expect(call.lines.single.unitCostPaise, 20000);
      expect(call.paidNowPaise, 50000);
      expect(call.paymentMethod, 'upi');
      expect(call.adjustmentPaise, 0);
      expect(call.dueDate, isNull);
      expect(find.text('Purchase recorded'), findsOneWidget);
      expect(find.text('₹1,500 on credit to Sharma Traders'), findsOneWidget);
    },
  );

  testWidgets('on credit records no payment and hides the method chips', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);

    await _tapText(tester, 'On credit');

    expect(find.text('Method'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    expect(find.text('UPI'), findsNothing);
    expect(find.byKey(const Key('purchase-paid-now')), findsNothing);
    expect(find.text('₹2,000 to pay to Sharma Traders'), findsOneWidget);

    await _save(tester);

    expect(repo.purchases, hasLength(1));
    final _PurchaseCall call = repo.purchases.single;
    expect(call.paidNowPaise, 0);
    expect(call.supplierId, 'sup-1');
    expect(find.text('Purchase recorded'), findsOneWidget);
    expect(find.text('₹2,000 on credit to Sharma Traders'), findsOneWidget);
  });

  testWidgets('partly paid refuses a payment above the bill total', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);
    await _tapText(tester, 'Partly paid');

    await _enter(tester, const Key('purchase-paid-now'), '3000');
    await _save(tester);

    expect(
      find.text('Paid now cannot be more than the bill total.'),
      findsOneWidget,
    );
    expect(repo.purchases, isEmpty);
    final ShadInput paidField = tester.widget<ShadInput>(
      find.descendant(
        of: find.byKey(const Key('purchase-paid-now')),
        matching: find.byType(ShadInput),
      ),
    );
    expect(paidField.focusNode?.hasFocus, isTrue);

    await _enter(tester, const Key('purchase-paid-now'), '0');
    await _save(tester);
    expect(find.text('Paid now must be above zero.'), findsOneWidget);
    expect(repo.purchases, isEmpty);

    await _enter(tester, const Key('purchase-paid-now'), '');
    await _save(tester);
    expect(find.text('Enter how much you paid now.'), findsOneWidget);
    expect(repo.purchases, isEmpty);
  });

  testWidgets('invalid unit cost and due date are rejected inline', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);

    await _enter(tester, const Key('purchase-unit-cost'), '');
    await _save(tester);
    expect(find.text('Enter the unit cost.'), findsOneWidget);
    expect(repo.purchases, isEmpty);
    final ShadInput costField = tester.widget<ShadInput>(
      find.descendant(
        of: find.byKey(const Key('purchase-unit-cost')),
        matching: find.byType(ShadInput),
      ),
    );
    expect(costField.focusNode?.hasFocus, isTrue);

    await _enter(tester, const Key('purchase-unit-cost'), '200');
    await _enter(tester, const Key('purchase-due-date'), '31/02/2027');
    await _save(tester);
    expect(find.text('Enter the due date as DD/MM/YYYY.'), findsOneWidget);
    expect(repo.purchases, isEmpty);
  });

  testWidgets('a supplier can be created inline and selected for the bill', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);

    await _openPicker(tester);
    await _tapText(tester, 'Add supplier');
    expect(find.text('New supplier'), findsOneWidget);

    // The picker row behind the dialog also says "Add supplier"; submit
    // through the dialog's own key.
    await tester.tap(find.byKey(const Key('supplier-create-submit')));
    await tester.pump();
    expect(find.text('Enter the supplier name.'), findsOneWidget);
    expect(repo.createdSuppliers, isEmpty);

    await _enter(tester, const Key('supplier-name'), 'Sharma Traders');
    await _enter(tester, const Key('supplier-phone'), '98200 11223');
    await tester.tap(find.byKey(const Key('supplier-create-submit')));
    await tester.pumpAndSettle();

    expect(repo.createdSuppliers, hasLength(1));
    expect(repo.createdSuppliers.single.businessId, demoBusinessId);
    expect(repo.createdSuppliers.single.name, 'Sharma Traders');
    expect(repo.createdSuppliers.single.phone, '98200 11223');
    expect(repo.createdSuppliers.single.email, isNull);
    expect(repo.createdSuppliers.single.address, isNull);

    expect(find.text('Supplier bill'), findsOneWidget);
    expect(find.text('Sharma Traders'), findsOneWidget);

    await _chooseOutlet(tester);
    await _enter(tester, const Key('stock-qty'), '1');
    await _save(tester);

    expect(repo.purchases, hasLength(1));
    expect(repo.purchases.single.supplierId, 'sup-new');
    expect(repo.purchases.single.paidNowPaise, 90000);
  });

  testWidgets('creating a supplier keeps the dialog open with a plain error', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));
    final _FakeRepository repo = _FakeRepository()
      ..nextSupplierError = const TenancyFailure(
        'The shop already has that supplier.',
      );
    await _open(tester, repo);

    await _openPicker(tester);
    await tester.tap(find.text('Add supplier'));
    await tester.pumpAndSettle();
    await _enter(tester, const Key('supplier-name'), 'Sharma Traders');
    await tester.tap(find.byKey(const Key('supplier-create-submit')));
    await tester.pumpAndSettle();

    expect(find.text('New supplier'), findsOneWidget);
    expect(find.text('The shop already has that supplier.'), findsOneWidget);
    expect(find.byKey(const Key('supplier-create-submit')), findsOneWidget);
  });

  testWidgets('an employee can add a supplier and record a purchase', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await tester.pumpWidget(_stockApp(repo, role: BusinessRole.employee));
    await tester.pumpAndSettle();

    await _chooseOutlet(tester);
    await _openPicker(tester);
    await tester.tap(find.text('Add supplier'));
    await tester.pumpAndSettle();
    await _enter(tester, const Key('supplier-name'), 'Sharma Traders');
    await tester.tap(find.byKey(const Key('supplier-create-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Transfer stock'), findsNothing);
    expect(find.text('Supplier bill'), findsOneWidget);
    await _save(tester);

    expect(repo.purchases, hasLength(1));
    expect(repo.purchases.single.supplierId, 'sup-new');
    expect(repo.purchases.single.paidNowPaise, 90000);
  });

  testWidgets('without a supplier the old stock movement is recorded', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1600));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _chooseOutlet(tester);
    await tester.enterText(find.byKey(const Key('stock-qty')), '7');
    await tester.pump();

    expect(find.text('Supplier'), findsOneWidget);
    expect(find.text('Choose supplier'), findsOneWidget);
    expect(find.text('Supplier bill'), findsNothing);
    await _save(tester);

    expect(repo.purchases, isEmpty);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'purchase');
    expect(repo.movements.single.qty, 7);
    expect(repo.movements.single.outlet, demoOutletId);
    expect(find.text('Stock updated'), findsOneWidget);
  });

  testWidgets('removing the supplier returns to the plain stock movement', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _chooseOutlet(tester);
    await _selectSupplier(tester, 'Sharma Traders');
    expect(find.text('Supplier bill'), findsOneWidget);

    await tester.tap(find.byKey(const Key('supplier-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Supplier bill'), findsNothing);
    expect(find.text('Choose supplier'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('stock-qty')), '2');
    await _save(tester);
    expect(repo.purchases, isEmpty);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.qty, 2);
  });

  testWidgets('supplier fields are hidden for Remove, Transfer and returns', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _chooseOutlet(tester);
    await _selectSupplier(tester, 'Sharma Traders');
    expect(find.text('Supplier bill'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-intent-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Supplier'), findsNothing);
    expect(find.text('Supplier bill'), findsNothing);

    await tester.tap(find.byKey(const Key('stock-intent-transfer')));
    await tester.pumpAndSettle();
    expect(find.text('Supplier'), findsNothing);
    expect(find.text('Supplier bill'), findsNothing);

    await tester.tap(find.byKey(const Key('stock-intent-add')));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Customer return');
    expect(find.text('Supplier'), findsNothing);
    expect(find.text('Supplier bill'), findsNothing);

    await _tapText(tester, 'Bought');
    expect(find.text('Supplier bill'), findsOneWidget);

    await tester.tap(find.byKey(const Key('stock-intent-remove')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('stock-qty')), '1');
    await _save(tester);
    expect(repo.purchases, isEmpty);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'waste');
    expect(repo.movements.single.qty, -1);
  });

  testWidgets('the dirty guard covers the supplier and bill fields', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);

    await _openPicker(tester);
    await tester.tap(find.text('Sharma Traders'));
    await tester.pumpAndSettle();
    await _enter(tester, const Key('purchase-bill-number'), 'MW-1');

    await _tapText(tester, 'Cancel');
    expect(find.text('Discard stock change?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stock-save')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(
            find.descendant(
              of: find.byKey(const Key('purchase-bill-number')),
              matching: find.byType(ShadInput),
            ),
          )
          .controller
          ?.text,
      'MW-1',
    );
  });

  testWidgets('saving shows progress, then records the purchase once', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository();
    final Completer<void> gate = Completer<void>();
    repo.purchaseGate = gate;
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);

    final Finder save = find.byKey(const Key('stock-save'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);
    expect(tester.widget<ShadButton>(save).onPressed, isNull);
    expect(repo.purchases, isEmpty);

    gate.complete();
    await tester.pumpAndSettle();
    expect(repo.purchases, hasLength(1));
    expect(find.text('Purchase recorded'), findsOneWidget);
  });

  testWidgets('a failed purchase stays on the form and shows a plain error', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1800));
    final _FakeRepository repo = _FakeRepository()
      ..nextPurchaseError = Exception('internal secret failure');
    await _open(tester, repo);
    await _fillPurchaseBasics(tester);
    await _save(tester);

    expect(find.byKey(const Key('stock-save')), findsOneWidget);
    expect(find.textContaining('internal secret'), findsNothing);
    expect(
      find.text('Something went wrong. Nothing was saved. Try again.'),
      findsOneWidget,
    );
    expect(repo.purchases, isEmpty);
    expect(repo.purchaseRequestIds, hasLength(1));
    expect(repo.purchaseRequestIds.single, isNotNull);

    await _save(tester);
    expect(repo.purchases, hasLength(1));
    expect(repo.purchaseRequestIds, hasLength(2));
    expect(repo.purchaseRequestIds.last, repo.purchaseRequestIds.first);
    expect(find.text('Purchase recorded'), findsOneWidget);
  });

  testWidgets('the supplier bill survives 200 % text at phone width', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(320, 900));
    final _FakeRepository repo = _FakeRepository();
    await _open(tester, repo);
    await _chooseOutlet(tester);
    await _selectSupplier(tester, 'Sharma Traders');

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await _openPicker(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(LucideIcons.x).last);
    await tester.pumpAndSettle();

    await _tapText(tester, 'Partly paid');
    await _enter(tester, const Key('purchase-paid-now'), '500');

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('stock-save')),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );
    expect(find.text('Supplier bill'), findsOneWidget);
    expect(find.text('Paying now ₹500 · On credit ₹400'), findsOneWidget);
    expect(find.byKey(const Key('stock-save')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('stock-save'))).height,
      greaterThanOrEqualTo(48),
    );
  });
}
