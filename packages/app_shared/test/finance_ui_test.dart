import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/finance/expense_form_page.dart';
import 'package:app_shared/src/screens/finance/finance_screen.dart';
import 'package:app_shared/src/screens/finance/payables_tab.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/finance/finance_format.dart';
import 'package:app_shared/src/widgets/ui/app_text_field.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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

class _GatedStore extends DemoStore {
  Completer<void>? customerPaymentGate;
  Completer<void>? expenseGate;
  int customerPaymentCalls = 0;
  int expenseCalls = 0;
  String? lastCustomerPaymentRequestId;
  String? lastExpenseRequestId;

  @override
  Future<String> recordCustomerPayment({
    required String businessId,
    required String customerId,
    required int amountPaise,
    required String method,
    required String outletId,
    String? saleId,
    String? note,
    String? clientRequestId,
  }) async {
    customerPaymentCalls++;
    lastCustomerPaymentRequestId = clientRequestId;
    final Completer<void> gate = Completer<void>();
    customerPaymentGate = gate;
    await gate.future;
    return super.recordCustomerPayment(
      businessId: businessId,
      customerId: customerId,
      amountPaise: amountPaise,
      method: method,
      outletId: outletId,
      saleId: saleId,
      note: note,
      clientRequestId: clientRequestId,
    );
  }

  @override
  Future<String> createExpense({
    required String businessId,
    required int amountPaise,
    required String category,
    required String paidFrom,
    String? outletId,
    String? payee,
    String? note,
    DateTime? incurredOn,
    String? clientRequestId,
  }) async {
    expenseCalls++;
    lastExpenseRequestId = clientRequestId;
    final Completer<void> gate = Completer<void>();
    expenseGate = gate;
    await gate.future;
    return super.createExpense(
      businessId: businessId,
      amountPaise: amountPaise,
      category: category,
      paidFrom: paidFrom,
      outletId: outletId,
      payee: payee,
      note: note,
      incurredOn: incurredOn,
      clientRequestId: clientRequestId,
    );
  }
}

class _RetryStore extends DemoStore {
  final List<String?> paymentRequestIds = <String?>[];
  final List<String?> supplierPaymentRequestIds = <String?>[];
  final List<String?> expenseRequestIds = <String?>[];
  bool failNextPayment = true;
  bool failNextSupplierPayment = true;
  bool failNextExpense = true;

  @override
  Future<String> recordCustomerPayment({
    required String businessId,
    required String customerId,
    required int amountPaise,
    required String method,
    required String outletId,
    String? saleId,
    String? note,
    String? clientRequestId,
  }) async {
    paymentRequestIds.add(clientRequestId);
    if (failNextPayment) {
      failNextPayment = false;
      throw const TenancyFailure('The connection dropped. Try again.');
    }
    return super.recordCustomerPayment(
      businessId: businessId,
      customerId: customerId,
      amountPaise: amountPaise,
      method: method,
      outletId: outletId,
      saleId: saleId,
      note: note,
      clientRequestId: clientRequestId,
    );
  }

  @override
  Future<String> recordSupplierPayment({
    required String purchaseId,
    required int amountPaise,
    required String method,
    DateTime? paidAt,
    String? reference,
    String? note,
    String? clientRequestId,
  }) async {
    supplierPaymentRequestIds.add(clientRequestId);
    if (failNextSupplierPayment) {
      failNextSupplierPayment = false;
      throw const TenancyFailure('The connection dropped. Try again.');
    }
    return super.recordSupplierPayment(
      purchaseId: purchaseId,
      amountPaise: amountPaise,
      method: method,
      paidAt: paidAt,
      reference: reference,
      note: note,
      clientRequestId: clientRequestId,
    );
  }

  @override
  Future<String> createExpense({
    required String businessId,
    required int amountPaise,
    required String category,
    required String paidFrom,
    String? outletId,
    String? payee,
    String? note,
    DateTime? incurredOn,
    String? clientRequestId,
  }) async {
    expenseRequestIds.add(clientRequestId);
    if (failNextExpense) {
      failNextExpense = false;
      throw const TenancyFailure('The connection dropped. Try again.');
    }
    return super.createExpense(
      businessId: businessId,
      amountPaise: amountPaise,
      category: category,
      paidFrom: paidFrom,
      outletId: outletId,
      payee: payee,
      note: note,
      incurredOn: incurredOn,
      clientRequestId: clientRequestId,
    );
  }
}

Widget _finance({
  String at = AppPath.finance,
  Session session = demoSession,
  DemoStore? store,
  DashboardData? dashboard,
  List<Expense>? expenses,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
  List<PurchaseBalance>? purchases,
}) => routedApp(
  at,
  session: session,
  store: store,
  repository: store,
  dashboard: dashboard,
  expenses: expenses,
  customers: customers,
  suppliers: suppliers,
  purchases: purchases,
);

void _size(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Finder _fieldByLabel(String label) => find.byWidgetPredicate(
  (Widget widget) => widget is AppTextField && widget.label == label,
);

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final Finder field = _fieldByLabel(label);
  expect(field, findsOneWidget, reason: 'field "$label"');
  await tester.enterText(
    find.descendant(of: field, matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  final Finder tab = find.descendant(
    of: find.byType(ChoiceChips<FinanceTab>),
    matching: find.text(label),
  );
  expect(tab, findsOneWidget, reason: 'Money tab "$label"');
  await _tap(tester, tab);
  await tester.pumpAndSettle();
}

DashboardData _lowDashboard() {
  const BusinessSummary low = BusinessSummary(
    revenuePaise: 100000,
    cogsPaise: 60000,
    saleCount: 1,
    itemsSold: 1,
    stockValuePaise: 0,
    lowStockCount: 0,
    outletCount: 1,
    productCount: 1,
  );
  return DashboardData(
    today: low,
    week: low,
    month: low,
    todaySeries: demoDashboard.todaySeries,
    weekSeries: demoDashboard.weekSeries,
    monthSeries: demoDashboard.monthSeries,
    salesActivity: const <SaleActivity>[],
  );
}

void main() {
  testWidgets(
    'owner sees all four sections and the overview adds up the period',
    (WidgetTester tester) async {
      _size(tester, const Size(1400, 1600));
      final DateTime today = DateTime.now();
      final DateTime yesterday = today.subtract(const Duration(days: 1));
      final List<Expense> expenses = <Expense>[
        Expense(
          id: 'e1',
          businessId: demoBusinessId,
          category: 'Utilities',
          amountPaise: 50000,
          paidFrom: 'cash',
          status: ExpenseStatus.approved,
          incurredOn: today,
          createdAt: today,
        ),
        Expense(
          id: 'e2',
          businessId: demoBusinessId,
          category: 'Repairs',
          amountPaise: 30000,
          paidFrom: 'cash',
          status: ExpenseStatus.approved,
          incurredOn: yesterday,
          createdAt: yesterday,
        ),
        Expense(
          id: 'e3',
          businessId: demoBusinessId,
          category: 'Transport',
          amountPaise: 20000,
          paidFrom: 'cash',
          status: ExpenseStatus.pending,
          incurredOn: today,
          createdAt: today,
        ),
        Expense(
          id: 'e4',
          businessId: demoBusinessId,
          category: 'Rent',
          amountPaise: 10000,
          paidFrom: 'cash',
          status: ExpenseStatus.rejected,
          incurredOn: today,
          createdAt: today,
        ),
      ];

      await tester.pumpWidget(
        _finance(
          expenses: expenses,
          customers: demoCustomers,
          suppliers: demoSuppliers,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Money home'), findsOneWidget);
      expect(find.text('Quick actions'), findsOneWidget);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Customers'), findsOneWidget);
      expect(find.text('Suppliers'), findsOneWidget);
      expect(find.text('Expenses'), findsWidgets);
      expect(find.text('Reports'), findsNWidgets(2));

      // Default report period is the last 7 days.
      expect(find.text('Revenue'), findsOneWidget);
      expect(find.text('Gross profit'), findsOneWidget);
      expect(find.text('Net profit'), findsOneWidget);
      expect(find.text('₹48,500'), findsOneWidget);
      expect(find.text('₹19,500'), findsOneWidget);
      expect(find.text('₹800'), findsOneWidget);
      expect(find.text('₹18,700'), findsOneWidget);
      expect(find.text('Customers owe you'), findsOneWidget);
      expect(find.text('₹750'), findsOneWidget);
      expect(find.text('You owe suppliers'), findsOneWidget);
      expect(find.text('₹2,500'), findsOneWidget);

      // Switching the period re-reads the same dashboard summary and only the
      // approved expenses inside that window.
      final Finder periodChips = find.byType(ChoiceChips<ReportPeriod>);
      await tester.tap(
        find.descendant(of: periodChips, matching: find.text('Today')),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.text('₹5,000'), findsOneWidget);
      expect(find.text('₹500'), findsOneWidget);
      expect(find.text('₹4,500'), findsOneWidget);
    },
  );

  testWidgets('a loss is named Loss and keeps its minus sign', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    final DateTime today = DateTime.now();
    await tester.pumpWidget(
      _finance(
        dashboard: _lowDashboard(),
        expenses: <Expense>[
          Expense(
            id: 'e1',
            businessId: demoBusinessId,
            category: 'Rent',
            amountPaise: 50000,
            paidFrom: 'bank',
            status: ExpenseStatus.approved,
            incurredOn: today,
            createdAt: today,
          ),
        ],
        customers: const <Customer>[],
        suppliers: const <SupplierBalance>[],
      ),
    );
    await tester.pumpAndSettle();
    final SemanticsHandle semantics = tester.ensureSemantics();

    expect(find.text('Loss'), findsOneWidget);
    expect(find.text('Net profit'), findsNothing);
    expect(find.text('-₹100'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Loss, -₹100, ')), findsOneWidget);
    expect(find.textContaining('Nothing due'), findsNothing);
    semantics.dispose();
  });

  testWidgets('overview loading shows dashes and an error offers Try again', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    final Completer<DashboardData> pending = Completer<DashboardData>();
    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((Ref ref) => pending.future),
          ],
          child: ShadApp(theme: AppTheme.light(), home: const FinanceScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('—'), findsAtLeastNWidgets(3));
    expect(find.textContaining('₹48,500'), findsNothing);
    expect(find.textContaining('Reading sales…'), findsWidgets);

    // Now a failed read: no raw exception, dashes stay, retry re-runs the read.
    int reads = 0;
    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            dashboardProvider.overrideWith((Ref ref) async {
              reads++;
              throw StateError('internal secret');
            }),
          ],
          child: ShadApp(theme: AppTheme.light(), home: const FinanceScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('internal secret'), findsNothing);
    expect(
      find.text(
        'Could not load this right now. Check your connection and try again.',
      ),
      findsWidgets,
    );
    expect(find.text('—'), findsAtLeastNWidgets(3));
    final int before = reads;
    await tester.tap(find.text('Try again').first);
    await tester.pump();
    expect(reads, greaterThan(before));
  });

  testWidgets('employee lands on My expenses and cannot open Udhaar', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(
        at: AppPath.financeTab('udhaar'),
        session: _employee,
        store: store,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My expenses'), findsWidgets);
    expect(find.text('Overview'), findsNothing);
    expect(find.text('Customers'), findsNothing);
    expect(find.text('Suppliers'), findsNothing);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsNothing);
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.textContaining('wait for an owner'), findsOneWidget);

    // A pasted khata link redirects an employee back to their expenses.
    await tester.pumpWidget(
      _finance(
        at: AppPath.customerKhata('c-0001'),
        session: _employee,
        store: store,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Udhaar khata'), findsNothing);
    expect(find.text('My expenses'), findsWidgets);
  });

  testWidgets('empty udhaar and supplier lists explain the empty state', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    await tester.pumpWidget(
      _finance(
        at: AppPath.financeTab('udhaar'),
        customers: const <Customer>[],
        suppliers: const <SupplierBalance>[],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No customers yet — add your first customer'),
      findsOneWidget,
    );
    expect(find.text('Add customer'), findsNWidgets(2));

    await _tapTab(tester, 'Suppliers');
    expect(find.text('Suppliers'), findsWidgets);
    expect(find.text('No supplier bills yet'), findsOneWidget);
    expect(
      find.textContaining('Inventory → Stock → Add stock → Bought'),
      findsWidgets,
    );
    expect(find.text('Add stock on credit'), findsNWidgets(2));
  });

  testWidgets('udhaar says all clear when customers exist and nothing is due', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    await tester.pumpWidget(
      _finance(
        at: AppPath.financeTab('udhaar'),
        customers: const <Customer>[
          Customer(
            id: 'c-clear',
            businessId: demoBusinessId,
            name: 'Clear Customer',
            active: true,
          ),
        ],
        suppliers: const <SupplierBalance>[],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing due — all khatas are clear'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
  });

  testWidgets('udhaar lists customers, searches, opens a khata and collects', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('udhaar'), store: store),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
    expect(find.text('9876543210'), findsOneWidget);
    expect(find.text('Priya Shah'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('0 bills'), findsOneWidget);

    await _enter(tester, 'Search customers', 'priya');
    await tester.pump();
    expect(find.text('Priya Shah'), findsOneWidget);
    expect(find.text('Rohan Mehta'), findsNothing);

    await _enter(tester, 'Search customers', 'nothing-like-this');
    await tester.pump();
    expect(find.text('No dues in this search'), findsOneWidget);
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Rohan Mehta'), findsOneWidget);

    await _enter(tester, 'Search customers', '9876');
    await tester.pump();
    expect(find.text('Rohan Mehta'), findsOneWidget);
    expect(find.text('Priya Shah'), findsNothing);
    await _enter(tester, 'Search customers', '');
    await tester.pump();

    await tester.tap(find.text('Rohan Mehta'));
    await tester.pumpAndSettle();

    expect(find.text('Udhaar khata'), findsOneWidget);
    expect(find.text('₹750 due'), findsOneWidget);
    expect(find.text('301126001'), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);
    expect(find.text('₹2,000'), findsOneWidget);
    expect(find.text('₹750'), findsOneWidget);
    expect(find.text('Collect payment'), findsOneWidget);

    await tester.tap(find.text('Collect payment'));
    await tester.pumpAndSettle();

    final Finder amountField = _fieldByLabel('Amount');
    expect(tester.widget<AppTextField>(amountField).controller.text, '750');
    expect(find.text('Main Road'), findsWidgets);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Card'), findsOneWidget);

    // More than the balance is refused under the field, before any write.
    await _enter(tester, 'Amount', '999');
    await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
    await tester.pumpAndSettle();
    expect(
      find.text('The payment is more than the outstanding balance.'),
      findsOneWidget,
    );
    expect(
      store.customerList
          .singleWhere((Customer c) => c.id == 'c-0001')
          .outstandingPaise,
      75000,
    );

    await _enter(tester, 'Amount', '500');
    await tester.tap(find.text('UPI'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
    await tester.pumpAndSettle();

    expect(find.text('Payment recorded'), findsOneWidget);
    expect(
      find.text('Rohan Mehta paid ₹500. Rohan Mehta still owes you ₹250.'),
      findsOneWidget,
    );
    expect(find.text('₹250 due'), findsOneWidget);
    expect(find.text('₹250'), findsWidgets);
    expect(find.text('₹2,500'), findsOneWidget);
    expect(
      store.customerList
          .singleWhere((Customer c) => c.id == 'c-0001')
          .outstandingPaise,
      25000,
    );

    // Clearing the rest leaves the khata clear and the action disabled.
    await tester.tap(find.text('Collect payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
    await tester.pumpAndSettle();
    expect(find.text('All clear'), findsOneWidget);
    expect(
      find.text('Rohan Mehta paid ₹250. Bill fully paid.'),
      findsOneWidget,
    );
    expect(
      store.customerList
          .singleWhere((Customer c) => c.id == 'c-0001')
          .outstandingPaise,
      0,
    );
    final ShadButton collect = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Collect payment'),
    );
    expect(collect.enabled, isFalse);
  });

  testWidgets('collect payment shows a busy label while recording', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    final _GatedStore store = _GatedStore();
    await tester.pumpWidget(
      _finance(at: AppPath.customerKhata('c-0001'), store: store),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Collect payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
    await tester.pump();

    expect(find.text('Recording payment…'), findsOneWidget);
    expect(store.customerPaymentCalls, 1);
    expect(store.customerPaymentGate, isNotNull);
    expect(store.lastCustomerPaymentRequestId, isNotNull);

    store.customerPaymentGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.textContaining('Bill fully paid.'), findsOneWidget);
  });

  testWidgets('payables expand bills and record a supplier payment for owner', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1800));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('payables'), store: store),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add supplier'), findsOneWidget);
    expect(find.text('Meridian Wholesale'), findsOneWidget);
    expect(find.text('You owe Meridian Wholesale ₹2,500'), findsOneWidget);
    expect(find.text('1 bill'), findsWidgets);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.text('MW-2041'), findsNothing);

    await _tap(tester, find.text('Meridian Wholesale'));
    await tester.pumpAndSettle();

    expect(find.text('MW-2041'), findsOneWidget);
    expect(find.text('KD-1180'), findsNothing);
    expect(find.text('Partially paid'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('₹4,000'), findsOneWidget);
    expect(find.text('₹1,500'), findsOneWidget);
    expect(find.text('₹2,500'), findsOneWidget);
    expect(find.text('Record payment'), findsOneWidget);

    await _tap(tester, find.text('Record payment'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppTextField>(_fieldByLabel('Amount')).controller.text,
      '2500',
    );
    final Finder dialog = find.byType(AppDialog);
    final Finder payButton = find.descendant(
      of: dialog,
      matching: find.widgetWithText(ShadButton, 'Record payment'),
    );

    await _enter(tester, 'Amount', '3000');
    await tester.tap(payButton);
    await tester.pumpAndSettle();
    expect(
      find.text('The payment is more than the balance due.'),
      findsOneWidget,
    );

    await _enter(tester, 'Amount', '1000');
    await tester.tap(find.text('UPI'));
    await tester.pump();
    await _enter(tester, 'Reference (optional)', 'UTR123');
    await _enter(tester, 'Note (optional)', 'Part payment');
    await tester.tap(payButton);
    await tester.pumpAndSettle();

    expect(find.text('Payment recorded'), findsOneWidget);
    expect(
      find.text(
        'You paid Meridian Wholesale ₹1,000. '
        'You still owe Meridian Wholesale ₹1,500.',
      ),
      findsOneWidget,
    );
    expect(find.text('You owe Meridian Wholesale ₹1,500'), findsOneWidget);
    expect(find.text('₹1,500'), findsWidgets);
    expect(find.text('₹2,500'), findsWidgets);
    expect(
      store.purchaseBalanceList
          .singleWhere((PurchaseBalance p) => p.id == 'pur-0001')
          .balancePaise,
      150000,
    );

    // Add a supplier: name is required, then the new row appears.
    await _tap(tester, find.text('Add supplier'));
    await tester.pumpAndSettle();
    expect(find.text('Add a supplier'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(ShadButton, 'Add supplier'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter the supplier name.'), findsOneWidget);

    await _enter(tester, 'Supplier name', 'New Supplier');
    await _enter(tester, 'Phone (optional)', '9000000000');
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(ShadButton, 'Add supplier'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Supplier added'), findsOneWidget);
    expect(find.text('New Supplier'), findsOneWidget);
    expect(
      store.supplierBalanceList.any(
        (SupplierBalance s) => s.name == 'New Supplier',
      ),
      isTrue,
    );
  });

  testWidgets('employees can add suppliers but not settle bills', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const PayablesTab()),
        session: _employee,
        store: store,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add supplier'), findsOneWidget);
    expect(
      find.text(
        'You can add suppliers and record purchases. Only an owner can '
        'settle supplier bills or void payments and purchases.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Only an owner can record supplier payments.'),
      findsNothing,
    );

    await _tap(tester, find.text('Meridian Wholesale'));
    await tester.pumpAndSettle();
    expect(find.text('MW-2041'), findsOneWidget);
    expect(find.text('Record payment'), findsNothing);

    // Adding a supplier is allowed at the counter.
    await _tap(tester, find.text('Add supplier'));
    await tester.pumpAndSettle();
    await _enter(tester, 'Supplier name', 'Counter Supplier');
    await _tap(
      tester,
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(ShadButton, 'Add supplier'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Counter Supplier'), findsOneWidget);
  });

  testWidgets('payables purchase rows announce once and use clear directions', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1800));
    final SemanticsHandle semantics = tester.ensureSemantics();
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('payables'), store: store),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Meridian Wholesale'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(RegExp(r'^Bill MW-2041, ')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets(
    'customer payment and expense retries reuse the same request id',
    (WidgetTester tester) async {
      _size(tester, const Size(1400, 1600));
      final _RetryStore store = _RetryStore();
      await tester.pumpWidget(
        _finance(at: AppPath.customerKhata('c-0001'), store: store),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Collect payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
      await tester.pumpAndSettle();
      expect(find.text('The connection dropped. Try again.'), findsOneWidget);
      await tester.tap(find.widgetWithText(ShadButton, 'Record payment'));
      await tester.pumpAndSettle();
      expect(store.paymentRequestIds, hasLength(2));
      expect(store.paymentRequestIds.first, isNotNull);
      expect(store.paymentRequestIds.last, store.paymentRequestIds.first);
      expect(find.text('Payment recorded'), findsOneWidget);

      await tester.pumpWidget(_finance(at: AppPath.newExpense, store: store));
      await tester.pumpAndSettle();
      await _enter(tester, 'Amount', '50');
      await _tap(tester, find.text('Refreshments'));
      await _tap(tester, find.text('Main Road'));
      await _tap(tester, find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(find.text('The connection dropped. Try again.'), findsOneWidget);
      await _tap(tester, find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(store.expenseRequestIds, hasLength(2));
      expect(store.expenseRequestIds.first, isNotNull);
      expect(store.expenseRequestIds.last, store.expenseRequestIds.first);
      expect(find.text('Expense saved'), findsOneWidget);
    },
  );

  testWidgets(
    'supplier payment retry reuses the same request id and clears wording',
    (WidgetTester tester) async {
      _size(tester, const Size(1400, 1800));
      final _RetryStore store = _RetryStore()..failNextSupplierPayment = true;
      await tester.pumpWidget(
        _finance(at: AppPath.financeTab('payables'), store: store),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Meridian Wholesale'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Record payment'));
      await tester.pumpAndSettle();
      final Finder payButton = find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(ShadButton, 'Record payment'),
      );
      await _enter(tester, 'Amount', '1000');
      await tester.tap(payButton);
      await tester.pumpAndSettle();
      expect(find.text('The connection dropped. Try again.'), findsOneWidget);
      await tester.tap(payButton);
      await tester.pumpAndSettle();
      expect(store.supplierPaymentRequestIds, hasLength(2));
      expect(store.supplierPaymentRequestIds.first, isNotNull);
      expect(
        store.supplierPaymentRequestIds.last,
        store.supplierPaymentRequestIds.first,
      );
      expect(find.text('Payment recorded'), findsOneWidget);
    },
  );

  testWidgets('owner approves, voids and searches expenses', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1800));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('expenses'), store: store),
    );
    await tester.pumpAndSettle();
    final SemanticsHandle semantics = tester.ensureSemantics();

    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Utilities'), findsOneWidget);
    expect(find.text('City Power'), findsOneWidget);
    expect(find.text('December shop electricity'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Void'), findsOneWidget);
    expect(find.bySemanticsLabel('Approve Utilities'), findsOneWidget);
    expect(find.bySemanticsLabel('Reject Utilities'), findsOneWidget);
    expect(find.bySemanticsLabel('Void expense Repairs'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('Approve Utilities'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for approval'), findsNothing);
    expect(find.text('Pending'), findsNothing);
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('Void'), findsNWidgets(2));
    expect(
      store.expenseList.singleWhere((Expense e) => e.id == 'exp-0001').status,
      ExpenseStatus.approved,
    );

    await _tap(tester, find.bySemanticsLabel('Void expense Repairs'));
    await tester.pumpAndSettle();
    expect(find.text('Void this expense?'), findsOneWidget);
    expect(find.textContaining('₹650 Repairs at Station Road'), findsOneWidget);
    await _tap(tester, find.text('Void expense'));
    await tester.pumpAndSettle();
    expect(find.text('Expense voided'), findsOneWidget);
    expect(find.text('Voided'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Void'), findsOneWidget);
    expect(
      store.expenseList.singleWhere((Expense e) => e.id == 'exp-0002').status,
      ExpenseStatus.voided,
    );

    // Search distinguishes no match from no expenses.
    await _enter(tester, 'Search expenses', 'nothing-like-this');
    await tester.pumpAndSettle();
    expect(find.text('No expenses match'), findsOneWidget);
    await _tap(tester, find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Utilities'), findsOneWidget);
    expect(find.text('Repairs'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('employee expenses are read-only with no approval controls', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1400));
    final DateTime today = DateTime.now();
    await tester.pumpWidget(
      _finance(
        at: AppPath.financeTab('expenses'),
        session: _employee,
        expenses: <Expense>[
          Expense(
            id: 'e1',
            businessId: demoBusinessId,
            outletId: demoOutletId,
            outletName: 'Main Road',
            category: 'Refreshments',
            payee: 'Tea stall',
            amountPaise: 12000,
            paidFrom: 'cash',
            status: ExpenseStatus.pending,
            incurredOn: today,
            createdAt: today,
            createdByName: 'Asha Patel',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('My expenses'), findsWidgets);
    expect(find.text('Refreshments'), findsOneWidget);
    expect(find.text('Tea stall'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    expect(find.text('Reject'), findsNothing);
    expect(find.text('Void'), findsNothing);
    expect(find.text('Add expense'), findsOneWidget);
  });

  testWidgets(
    'expense form validates, focuses, guards and saves with a busy label',
    (WidgetTester tester) async {
      _size(tester, const Size(1400, 1800));
      final DateTime today = DateTime.now();
      final _GatedStore store = _GatedStore();
      await tester.pumpWidget(_finance(at: AppPath.newExpense, store: store));
      await tester.pumpAndSettle();

      expect(
        find.text('Bought stock to sell? Use Add stock instead.'),
        findsOneWidget,
      );
      for (final String category in expenseCategories) {
        expect(find.text(category), findsOneWidget, reason: category);
      }
      for (final String label in <String>[
        'Amount',
        'Category',
        'Paid from',
        'Outlet',
        'Date',
        'Payee (optional)',
        'Note (optional)',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Business-wide'), findsOneWidget);
      expect(find.text('Main Road'), findsOneWidget);
      expect(find.text('Station Road'), findsOneWidget);

      await _tap(tester, find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the amount.'), findsOneWidget);
      expect(find.text('Choose a category.'), findsOneWidget);
      expect(find.text('Choose where this expense belongs.'), findsOneWidget);
      final EditableText amountEdit = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(expenseAmountKey),
          matching: find.byType(EditableText),
        ),
      );
      expect(amountEdit.focusNode.hasFocus, isTrue);

      await _enter(tester, 'Amount', '0');
      await _tap(tester, find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount above zero.'), findsOneWidget);

      await _enter(tester, 'Amount', '12.345');
      await _tap(tester, find.text('Save expense'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount like 250 or 250.50.'), findsOneWidget);

      await _enter(tester, 'Amount', '120');
      await _tap(tester, find.text('Repairs'));
      await _tap(tester, find.text('Main Road'));
      await _tap(tester, find.text('UPI'));
      await _enter(tester, 'Payee (optional)', 'New Repair Co');
      await _enter(tester, 'Note (optional)', 'Shutter repair');
      await tester.pumpAndSettle();
      expect(find.text('Choose a category.'), findsNothing);

      final String todayText = DateFormat('EEE, d MMM yyyy')
          .format(DateTime.now());
      final String yesterdayText = DateFormat('EEE, d MMM yyyy')
          .format(DateTime.now().subtract(const Duration(days: 1)));
      expect(find.text(todayText), findsOneWidget);
      await _tap(tester, find.byIcon(LucideIcons.chevronLeft));
      expect(find.text(yesterdayText), findsOneWidget);
      await _tap(tester, find.byIcon(LucideIcons.chevronRight));
      expect(find.text(todayText), findsOneWidget);

      // Cancel asks before throwing away typed work; Keep editing stays here.
      await _tap(tester, find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard expense?'), findsOneWidget);
      expect(
        find.text('The expense you started has not been saved.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppTextField>(_fieldByLabel('Payee (optional)'))
            .controller
            .text,
        'New Repair Co',
      );

      await _tap(tester, find.text('Save expense'));
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(store.expenseCalls, 1);
      expect(store.expenseGate, isNotNull);

      store.expenseGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Expense saved'), findsOneWidget);
      expect(find.text('₹120 for Repairs is recorded.'), findsOneWidget);
      expect(find.text('Add expense'), findsOneWidget);
      expect(find.text('New Repair Co'), findsOneWidget);

      final Expense saved = store.expenseList.firstWhere(
        (Expense e) => e.payee == 'New Repair Co',
      );
      expect(saved.amountPaise, 12000);
      expect(saved.category, 'Repairs');
      expect(saved.paidFrom, 'upi');
      expect(saved.outletId, demoOutletId);
      expect(saved.note, 'Shutter repair');
      expect(saved.incurredOn, DateTime(today.year, today.month, today.day));
    },
  );

  testWidgets(
    'employee submits an expense without Business-wide and sees Submitting…',
    (WidgetTester tester) async {
      _size(tester, const Size(1400, 1600));
      final _GatedStore store = _GatedStore();
      await tester.pumpWidget(
        _finance(at: AppPath.newExpense, session: _employee, store: store),
      );
      await tester.pumpAndSettle();

      expect(find.text('Business-wide'), findsNothing);
      expect(find.text('Submit expense'), findsOneWidget);

      await _enter(tester, 'Amount', '50');
      await _tap(tester, find.text('Refreshments'));
      await _tap(tester, find.text('Main Road'));
      await _tap(tester, find.text('Submit expense'));
      await tester.pump();
      expect(find.text('Submitting…'), findsOneWidget);
      expect(find.text('Saving…'), findsNothing);

      store.expenseGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Sent for approval'), findsOneWidget);
      expect(
        find.text('An owner will decide on ₹50 for Refreshments.'),
        findsOneWidget,
      );
      expect(find.text('My expenses'), findsWidgets);
      final Expense saved = store.expenseList.firstWhere(
        (Expense e) => e.category == 'Refreshments',
      );
      expect(saved.amountPaise, 5000);
      expect(saved.paidFrom, 'cash');
      expect(saved.outletId, demoOutletId);
      expect(saved.status, ExpenseStatus.pending);
    },
  );

  testWidgets('system back on a dirty expense form asks before discarding', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    await tester.pumpWidget(
      _finance(at: AppPath.newExpense, store: DemoStore()),
    );
    await tester.pumpAndSettle();
    await _enter(tester, 'Amount', '50');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard expense?'), findsOneWidget);

    await _tap(tester, find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Discard expense?'), findsNothing);
    expect(find.text('Save expense'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard expense?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.text('Discard expense?'), findsNothing);
  });

  testWidgets('finance tabs, khata and dialogs survive 320 px at 200% text', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(320, 1200), textScale: 2);
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_finance(at: AppPath.finance, store: store));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final String tab in <String>['Customers', 'Suppliers', 'Expenses']) {
      await _tapTab(tester, tab);
      expect(tester.takeException(), isNull, reason: tab);
    }
    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.pumpWidget(
      _finance(at: AppPath.customerKhata('c-0001'), store: store),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Udhaar khata'), findsOneWidget);

    await _tap(tester, find.text('Collect payment'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Record payment'), findsWidgets);

    await tester.pumpWidget(_finance(at: AppPath.newExpense, store: store));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.text('Bought stock to sell? Use Add stock instead.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Enter the amount.'), findsOneWidget);
  });

  testWidgets('Money overview quick actions are labelled and add records', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1800));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_finance(at: AppPath.finance, store: store));
    await tester.pumpAndSettle();

    expect(find.text('Money home'), findsOneWidget);
    expect(find.text('Quick actions'), findsOneWidget);
    for (final String label in <String>[
      'Add expense',
      'Add customer',
      'Add supplier',
      'Customers & udhaar',
      'Suppliers to pay',
      'Reports',
    ]) {
      final Finder button = find.widgetWithText(ShadButton, label);
      expect(button, findsOneWidget, reason: label);
      expect(
        tester.getSize(button).height,
        greaterThanOrEqualTo(AppTheme.controlHeight),
        reason: label,
      );
    }

    await _tap(tester, find.widgetWithText(ShadButton, 'Add customer'));
    await tester.pumpAndSettle();
    expect(find.text('New customer'), findsOneWidget);
    await _enter(tester, 'Name (required)', 'Meena Kirana');
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(ShadButton, 'Add customer'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Customer added'), findsOneWidget);
    expect(
      store.customerList.any((Customer c) => c.name == 'Meena Kirana'),
      isTrue,
    );

    await _tap(tester, find.widgetWithText(ShadButton, 'Add supplier'));
    await tester.pumpAndSettle();
    expect(find.text('Add a supplier'), findsOneWidget);
    await _enter(tester, 'Supplier name', 'Sharma Traders');
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(ShadButton, 'Add supplier'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Supplier added'), findsOneWidget);
    expect(
      store.supplierBalanceList.any(
        (SupplierBalance s) => s.name == 'Sharma Traders',
      ),
      isTrue,
    );

    await _tap(tester, find.widgetWithText(ShadButton, 'Customers & udhaar'));
    await tester.pumpAndSettle();
    expect(find.text('Meena Kirana'), findsOneWidget);
  });

  testWidgets('Money quick actions reach the expense form and Reports', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1800));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(_finance(at: AppPath.finance, store: store));
    await tester.pumpAndSettle();

    await _tap(tester, find.widgetWithText(ShadButton, 'Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Outlet comparison'), findsOneWidget);

    // Back returns to Money.
    await _tap(tester, find.widgetWithText(ShadButton, 'Money'));
    await tester.pumpAndSettle();
    expect(find.text('Money home'), findsOneWidget);

    await _tap(tester, find.widgetWithText(ShadButton, 'Add expense'));
    await tester.pumpAndSettle();
    expect(find.text('Record what you paid for the shop.'), findsOneWidget);
    expect(
      find.text('Bought stock to sell? Use Add stock instead.'),
      findsOneWidget,
    );

    // Back from the expense form returns to the Expenses tab under Money.
    await _tap(tester, find.widgetWithText(ShadButton, 'Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.text('Waiting for approval'), findsOneWidget);
  });

  testWidgets('Customers tab adds a customer and refreshes the list', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('udhaar'), store: store),
    );
    await tester.pumpAndSettle();

    expect(find.text('Customers'), findsWidgets);
    expect(find.textContaining('udhaar (khata)'), findsOneWidget);
    await _tap(tester, find.text('Add customer'));
    await tester.pumpAndSettle();
    expect(find.text('New customer'), findsOneWidget);
    await _enter(tester, 'Name (required)', 'Meena Kirana');
    await tester.tap(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.widgetWithText(ShadButton, 'Add customer'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Customer added'), findsOneWidget);
    expect(find.text('Meena Kirana'), findsOneWidget);
    expect(
      store.customerList.any((Customer c) => c.name == 'Meena Kirana'),
      isTrue,
    );
  });

  testWidgets('Suppliers tab records purchases through Inventory', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(1400, 1600));
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      _finance(at: AppPath.financeTab('payables'), store: store),
    );
    await tester.pumpAndSettle();

    expect(find.text('Suppliers'), findsWidgets);
    expect(find.textContaining('You owe suppliers'), findsOneWidget);
    expect(find.text('Add supplier'), findsOneWidget);
    expect(find.text('Add stock on credit'), findsOneWidget);
    expect(
      find.textContaining('Inventory → Stock → Add stock → Bought'),
      findsOneWidget,
    );

    await _tap(tester, find.text('Add stock on credit'));
    await tester.pumpAndSettle();
    expect(find.byType(InventoryScreen), findsOneWidget);
  });
}
