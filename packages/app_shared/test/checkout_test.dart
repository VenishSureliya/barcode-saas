import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/sales/checkout_payment_section.dart';
import 'package:app_shared/src/widgets/ui/app_text_field.dart';
import 'package:app_shared/src/widgets/ui/sale_confetti.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef _SaleCall = ({
  String outletId,
  List<SaleLineDraft> lines,
  String? paymentMethod,
  String? customerId,
  String? customerName,
  int? amountPaidPaise,
  String? clientRequestId,
  String? depositMethod,
});

class _CheckoutRepository extends TenancyRepository {
  _CheckoutRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<_SaleCall> calls = <_SaleCall>[];
  final List<({String name, String? phone})> created =
      <({String name, String? phone})>[];
  String? refusal;
  Completer<String>? gate;

  @override
  Future<String> recordSale({
    required String businessId,
    required String outletId,
    required List<SaleLineDraft> lines,
    String? paymentMethod,
    String? customerId,
    String? customerName,
    int? amountPaidPaise,
    String? clientRequestId,
    String? depositMethod,
  }) async {
    calls.add((
      outletId: outletId,
      lines: lines,
      paymentMethod: paymentMethod,
      customerId: customerId,
      customerName: customerName,
      amountPaidPaise: amountPaidPaise,
      clientRequestId: clientRequestId,
      depositMethod: depositMethod,
    ));
    if (refusal case final String message) throw TenancyFailure(message);
    if (gate case final Completer<String> pending) return pending.future;
    return 'sale-0001';
  }

  @override
  Future<String> createCustomer({
    required String businessId,
    required String name,
    String? phone,
  }) async {
    created.add((name: name, phone: phone));
    return 'c-new-${created.length}';
  }
}

final List<Customer> _customers = <Customer>[
  const Customer(
    id: 'c-0001',
    businessId: demoBusinessId,
    name: 'Rohan Mehta',
    phone: '9876543210',
    active: true,
    outstandingPaise: 75000,
  ),
  const Customer(
    id: 'c-0002',
    businessId: demoBusinessId,
    name: 'Priya Shah',
    phone: '9822011223',
    active: true,
    outstandingPaise: 0,
  ),
  const Customer(
    id: 'c-0003',
    businessId: demoBusinessId,
    name: 'Kabir Rao',
    active: true,
  ),
];

Widget _till(
  _CheckoutRepository repository, {
  List<Customer>? customers,
  List<Product>? products,
}) => routedApp(
  AppPath.cart,
  repository: repository,
  customers: customers ?? _customers,
  products: products,
);

void _sized(WidgetTester tester, {Size size = const Size(1200, 1800)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

ScanServiceController _scanner(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.text('Basket')))
        .read(scanServiceProvider);

Future<void> _scanLamp(WidgetTester tester) async {
  _scanner(tester).reportGunScan('8901234567891');
  await tester.pumpAndSettle();
}

Future<void> _openUdhaar(WidgetTester tester) async {
  final Finder target = find.text('Udhaar');
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _chooseCustomer(WidgetTester tester, String name) async {
  final Finder target = find.text(name);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Finder _recordButton(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(ShadButton));

Finder _fieldInput(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (Widget widget) => widget is AppTextField && widget.label == label,
  ),
  matching: find.byType(ShadInput),
);

Future<void> _enterReceived(WidgetTester tester, String value) async {
  final Finder field = _fieldInput('Received now');
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  test('fractional units allow decimals and counted units stay whole', () {
    expect(quantityAllowsFraction('kg'), isTrue);
    expect(quantityAllowsFraction('m'), isTrue);
    expect(quantityAllowsFraction('l'), isTrue);
    expect(quantityAllowsFraction('pc'), isFalse);
    expect(quantityAllowsFraction('box'), isFalse);
  });

  test('received amount parses blank, partial, full and over amounts', () {
    expect(parseReceivedAmount('', 150000), (paise: 0, error: null));
    expect(parseReceivedAmount('500', 150000), (paise: 50000, error: null));
    expect(parseReceivedAmount('499.50', 150000), (paise: 49950, error: null));
    expect(
      parseReceivedAmount('0', 150000).error,
      'Enter an amount greater than zero.',
    );
    expect(
      parseReceivedAmount('1500', 150000).error,
      'For the full total, choose Paid.',
    );
    expect(
      parseReceivedAmount('1501', 150000).error,
      'Received now cannot be more than ₹1,500.',
    );
    expect(parseReceivedAmount('abc', 150000).error, 'Enter a valid amount.');
  });

  testWidgets('a paid cash sale records method cash and shows confetti once', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);

    expect(find.text('Payment'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
    expect(_recordButton('Record sale'), findsOneWidget);

    await tester.tap(find.text('Record sale'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byKey(SaleConfetti.overlayKey), findsOneWidget);
    await tester.pump(SaleConfetti.duration);
    await tester.pumpAndSettle();

    expect(repository.calls, hasLength(1));
    final _SaleCall call = repository.calls.single;
    expect(call.paymentMethod, 'cash');
    expect(call.customerId, isNull);
    expect(call.customerName, isNull);
    expect(call.amountPaidPaise, isNull);
    expect(call.depositMethod, isNull);
    expect(call.clientRequestId, isNotNull);
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    expect(find.text('Share receipt'), findsOneWidget);
  });

  for (final String method in <String>['UPI', 'Card']) {
    testWidgets('a paid $method sale records its method without confetti', (
      WidgetTester tester,
    ) async {
      _sized(tester);
      final _CheckoutRepository repository = _CheckoutRepository();
      await tester.pumpWidget(_till(repository));
      await tester.pumpAndSettle();
      await _scanLamp(tester);

      await tester.tap(find.text(method));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record sale'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
      await tester.pumpAndSettle();
      expect(repository.calls.single.paymentMethod, method.toLowerCase());
      expect(find.text('Share receipt'), findsOneWidget);
    });
  }

  testWidgets('a paid UPI sale shows Recording… and ignores a second tap', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository()
      ..gate = Completer<String>();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await tester.tap(find.text('UPI'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Record sale'));
    await tester.pump();
    expect(find.text('Recording…'), findsOneWidget);
    expect(_recordButton('Recording…'), findsOneWidget);

    await tester.tap(find.text('Recording…'), warnIfMissed: false);
    await tester.pump();
    expect(repository.calls, hasLength(1));

    repository.gate!.complete('sale-0001');
    await tester.pumpAndSettle();
    expect(find.text('Share receipt'), findsOneWidget);
  });

  testWidgets('udhaar requires a customer before it can be recorded', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);

    expect(find.text('Record sale · ₹1,500 udhaar'), findsOneWidget);
    await tester.tap(find.text('Record sale · ₹1,500 udhaar'));
    await tester.pumpAndSettle();

    expect(repository.calls, isEmpty);
    expect(find.text('Choose a customer for udhaar.'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);
  });

  testWidgets('customer search matches name or phone and shows dues', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);

    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
    expect(find.text('No phone added'), findsOneWidget);

    await tester.enterText(_fieldInput('Customer'), '9822');
    await tester.pumpAndSettle();
    expect(find.text('Priya Shah'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsNothing);

    await tester.enterText(_fieldInput('Customer'), '9876');
    await tester.pumpAndSettle();
    await _chooseCustomer(tester, 'Rohan Mehta');

    expect(find.text('9876543210'), findsOneWidget);
    expect(find.text('₹750 due'), findsWidgets);
    expect(find.text('Change'), findsOneWidget);
  });

  testWidgets(
    'customer picker caps the initial list, searches and offers Clear search',
    (WidgetTester tester) async {
      _sized(tester);
      final _CheckoutRepository repository = _CheckoutRepository();
      final List<Customer> many = <Customer>[
        for (int i = 1; i <= 10; i++)
          Customer(
            id: 'c-$i',
            businessId: demoBusinessId,
            name: 'Customer ${i.toString().padLeft(2, '0')}',
            phone: '90000000${i.toString().padLeft(2, '0')}',
            active: true,
          ),
      ];
      await tester.pumpWidget(_till(repository, customers: many));
      await tester.pumpAndSettle();
      await _scanLamp(tester);
      await _openUdhaar(tester);

      expect(find.text('Customer 01'), findsOneWidget);
      expect(find.text('Customer 08'), findsOneWidget);
      expect(find.text('Customer 09'), findsNothing);
      expect(
        find.textContaining(
          'Showing 8 of 10 customers. Type a name or phone number',
        ),
        findsOneWidget,
      );

      await tester.enterText(_fieldInput('Customer'), 'Customer 10');
      await tester.pumpAndSettle();
      expect(find.text('9000000010'), findsOneWidget);
      expect(find.text('Customer 01'), findsNothing);

      await tester.enterText(_fieldInput('Customer'), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No customers match “zzz”.'), findsOneWidget);
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Customer 01'), findsOneWidget);
      expect(find.text('Customer 09'), findsNothing);
      expect(
        tester
            .widget<AppTextField>(
              find.byWidgetPredicate(
                (Widget widget) =>
                    widget is AppTextField && widget.label == 'Customer',
              ),
            )
            .controller
            .text,
        isEmpty,
      );
    },
  );

  testWidgets('Clear sale asks before emptying the basket', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.text('Basket')),
    );
    container.read(saleBasketProvider.notifier).add(demoProducts[0]);
    await tester.pumpAndSettle();

    expect(find.text('2 items'), findsOneWidget);
    await tester.tap(find.text('Clear sale'));
    await tester.pumpAndSettle();
    expect(find.text('Clear 2 items?'), findsOneWidget);
    expect(find.text('Keep sale'), findsOneWidget);

    await tester.tap(find.text('Keep sale'));
    await tester.pumpAndSettle();
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);

    await tester.tap(find.text('Clear sale'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Clear sale'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing in the basket'), findsOneWidget);
  });

  testWidgets('quick-add creates a customer and selects it for udhaar', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);

    await tester.tap(find.text('Add customer'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.text('Name (required)'), findsOneWidget);
    expect(find.text('Phone (optional)'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Add customer'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter the customer name.'), findsOneWidget);
    expect(repository.created, isEmpty);

    await tester.enterText(_fieldInput('Name (required)'), 'Ramesh Kumar');
    await tester.enterText(_fieldInput('Phone (optional)'), '9876501234');
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Add customer'),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.created.single.name, 'Ramesh Kumar');
    expect(repository.created.single.phone, '9876501234');
    expect(find.byType(AppDialog), findsNothing);
    expect(find.text('Ramesh Kumar'), findsOneWidget);
    expect(find.text('9876501234'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    await tester.tap(find.text('Record sale · ₹1,500 udhaar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    await tester.pumpAndSettle();

    final _SaleCall call = repository.calls.single;
    expect(call.paymentMethod, 'credit');
    expect(call.customerId, 'c-new-1');
    expect(call.customerName, 'Ramesh Kumar');
    expect(call.amountPaidPaise, 0);
    expect(call.clientRequestId, isNotNull);
    expect(find.text('Udhaar recorded'), findsOneWidget);
  });

  testWidgets('a full udhaar sale records credit with zero paid', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);
    await _chooseCustomer(tester, 'Priya Shah');

    expect(find.text('Record sale · ₹1,500 udhaar'), findsOneWidget);
    await tester.tap(find.text('Record sale · ₹1,500 udhaar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    await tester.pumpAndSettle();

    expect(repository.calls, hasLength(1));
    final _SaleCall call = repository.calls.single;
    expect(call.paymentMethod, 'credit');
    expect(call.customerId, 'c-0002');
    expect(call.customerName, 'Priya Shah');
    expect(call.amountPaidPaise, 0);
    expect(call.clientRequestId, isNotNull);
    expect(call.depositMethod, 'cash');
    expect(find.text('Udhaar recorded'), findsOneWidget);
    expect(find.textContaining('₹1,500 due from Priya Shah'), findsOneWidget);
  });

  testWidgets('a partial deposit shows its method and udhaar copy', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);
    await _chooseCustomer(tester, 'Rohan Mehta');

    expect(find.text('Received via'), findsNothing);
    await _enterReceived(tester, '500');
    expect(find.text('Received via'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);
    expect(find.text('Record sale · ₹1,000 udhaar'), findsOneWidget);
    expect(find.text('₹500 received · ₹1,000 on udhaar'), findsOneWidget);

    await tester.tap(find.text('UPI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record sale · ₹1,000 udhaar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byKey(SaleConfetti.overlayKey), findsNothing);
    await tester.pumpAndSettle();

    final _SaleCall call = repository.calls.single;
    expect(call.paymentMethod, 'credit');
    expect(call.customerId, 'c-0001');
    expect(call.customerName, 'Rohan Mehta');
    expect(call.amountPaidPaise, 50000);
    expect(call.depositMethod, 'upi');
    expect(call.clientRequestId, isNotNull);
    expect(find.text('Udhaar recorded'), findsOneWidget);
    expect(find.textContaining('₹500 received, ₹1,000 due'), findsOneWidget);
  });

  testWidgets('Received now validates zero, full, over and malformed amounts', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);
    await _chooseCustomer(tester, 'Priya Shah');

    await _enterReceived(tester, '0');
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);

    await _enterReceived(tester, '.');
    expect(find.text('Enter a valid amount.'), findsOneWidget);

    await _enterReceived(tester, '1500');
    expect(find.text('For the full total, choose Paid.'), findsOneWidget);
    expect(find.text('Record sale · ₹1,500 udhaar'), findsOneWidget);

    await _enterReceived(tester, '2000');
    expect(
      find.text('Received now cannot be more than ₹1,500.'),
      findsOneWidget,
    );

    await _enterReceived(tester, '1501');
    expect(find.text('Record sale · ₹1,500 udhaar'), findsOneWidget);
    await tester.tap(find.text('Record sale · ₹1,500 udhaar'));
    await tester.pumpAndSettle();
    expect(repository.calls, isEmpty);
  });

  testWidgets('a failed udhaar sale keeps basket, customer and mode', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository()
      ..refusal = 'The customer is inactive.';
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);
    await _chooseCustomer(tester, 'Rohan Mehta');
    await _enterReceived(tester, '200');

    await tester.tap(find.text('Record sale · ₹1,300 udhaar'));
    await tester.pumpAndSettle();

    expect(find.text('The customer is inactive.'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('Record sale · ₹1,300 udhaar'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);

    // Retrying the same submission reuses the same idempotency key.
    expect(repository.calls, hasLength(1));
    final String? firstId = repository.calls.single.clientRequestId;
    expect(firstId, isNotNull);
    repository.refusal = null;
    await tester.tap(find.text('Record sale · ₹1,300 udhaar'));
    await tester.pumpAndSettle();
    expect(repository.calls, hasLength(2));
    expect(repository.calls.last.clientRequestId, firstId);
  });

  testWidgets('a sale scan token is ignored by the cart product flow', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();

    _scanner(tester).reportGunScan(saleScanCode('011226001'));
    await tester.pumpAndSettle();

    expect(find.textContaining('is not in the catalogue'), findsNothing);
    expect(find.textContaining('Not in the catalogue'), findsNothing);
    expect(find.text('Nothing in the basket'), findsOneWidget);
    expect(find.bySemanticsLabel('1 in basket'), findsNothing);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.text('Basket')),
    );
    container
        .read(pendingSaleScansProvider.notifier)
        .offer(saleScanCode('011226001'));
    await tester.pumpAndSettle();
    expect(find.textContaining('is not in the catalogue'), findsNothing);
    expect(find.text('Nothing in the basket'), findsOneWidget);
  });

  testWidgets('a 1.5 kg line sells fractional quantity', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    final Product lampKg = Product(
      id: demoProducts[1].id,
      businessId: demoProducts[1].businessId,
      name: demoProducts[1].name,
      unit: 'kg',
      barcode: demoProducts[1].barcode,
      category: demoProducts[1].category,
      costPaise: demoProducts[1].costPaise,
      pricePaise: demoProducts[1].pricePaise,
      reorderPoint: demoProducts[1].reorderPoint,
      active: true,
      createdAt: demoProducts[1].createdAt,
    );
    await tester.pumpWidget(
      _till(repository, products: <Product>[demoProducts[0], lampKg]),
    );
    await tester.pumpAndSettle();
    await _scanLamp(tester);

    final Finder quantity = find.bySemanticsLabel('1 in basket');
    await tester.ensureVisible(quantity);
    await tester.tap(quantity);
    await tester.pumpAndSettle();
    expect(find.text('Edit quantity'), findsOneWidget);
    expect(find.text('Quantity (kg)'), findsOneWidget);

    await tester.enterText(_fieldInput('Quantity (kg)'), '0');
    await tester.tap(find.text('Set quantity'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a quantity greater than zero.'), findsOneWidget);
    expect(find.text('Edit quantity'), findsOneWidget);

    await tester.enterText(_fieldInput('Quantity (kg)'), '1.5');
    await tester.tap(find.text('Set quantity'));
    await tester.pumpAndSettle();

    expect(find.text('Edit quantity'), findsNothing);
    expect(find.bySemanticsLabel('1.5 in basket'), findsOneWidget);
    expect(find.text('₹2,250'), findsWidgets);

    await tester.tap(find.text('Record sale'));
    await tester.pumpAndSettle();
    expect(repository.calls.single.lines.single.qty, 1.5);
  });

  testWidgets('a counted unit rejects a fractional quantity', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);

    final Finder quantity = find.bySemanticsLabel('1 in basket');
    await tester.ensureVisible(quantity);
    await tester.tap(quantity);
    await tester.pumpAndSettle();
    await tester.enterText(_fieldInput('Quantity (pc)'), '1.5');
    await tester.tap(find.text('Set quantity'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a whole number of pc.'), findsOneWidget);
    expect(find.text('Edit quantity'), findsOneWidget);
  });

  testWidgets('the quantity dialog survives 200 % text on a small phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);

    final Finder quantity = find.bySemanticsLabel('1 in basket');
    await tester.ensureVisible(quantity);
    await tester.pumpAndSettle();
    await tester.tap(quantity);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Edit quantity'), findsOneWidget);
    expect(find.text('Quantity (pc)'), findsOneWidget);
    expect(find.text('Set quantity'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('udhaar checkout survives 200 % text on a small phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final _CheckoutRepository repository = _CheckoutRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();
    await _scanLamp(tester);
    await _openUdhaar(tester);
    await _chooseCustomer(tester, 'Rohan Mehta');
    await _enterReceived(tester, '500');

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byType(CheckoutPaymentSection),
        matching: find.byType(FittedBox),
      ),
      findsNothing,
    );
    expect(find.text('Record sale · ₹1,000 udhaar'), findsOneWidget);
  });
}
