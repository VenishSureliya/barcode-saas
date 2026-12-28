import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('BillPaymentStatus', () {
    test('parses the database labels and shows the words a person reads', () {
      expect(BillPaymentStatus.parse('pending'), BillPaymentStatus.pending);
      expect(
        BillPaymentStatus.parse('partially_paid'),
        BillPaymentStatus.partiallyPaid,
      );
      expect(BillPaymentStatus.parse('paid'), BillPaymentStatus.paid);
      expect(BillPaymentStatus.parse('cancelled'), BillPaymentStatus.cancelled);
      expect(BillPaymentStatus.pending.label, 'Pending');
      expect(BillPaymentStatus.partiallyPaid.label, 'Partially paid');
      expect(BillPaymentStatus.paid.label, 'Paid');
      expect(BillPaymentStatus.cancelled.label, 'Cancelled');
    });

    test('a missing or unknown status reads as paid, never as a debt', () {
      expect(BillPaymentStatus.parse(null), BillPaymentStatus.paid);
      expect(BillPaymentStatus.parse('something_new'), BillPaymentStatus.paid);
    });

    test('writes the canonical database value back', () {
      expect(BillPaymentStatus.partiallyPaid.dbValue, 'partially_paid');
      expect(BillPaymentStatus.cancelled.dbValue, 'cancelled');
    });
  });

  group('bill numbers', () {
    test('formatBillNo is DDMMYY plus a sequence padded to three digits', () {
      expect(formatBillNo(DateTime(2026, 12, 1), 1), '011226001');
      expect(formatBillNo(DateTime(2026, 1, 5), 42), '050126042');
      expect(formatBillNo(DateTime(2026, 11, 30), 1000), '3011261000');
    });

    test('normaliseBillNoInput removes spaces and hyphens and upper-cases', () {
      expect(normaliseBillNoInput(' 0112-26001 '), '011226001');
      expect(normaliseBillNoInput('gsb 011226001'), 'GSB011226001');
    });

    test('a sale scan code is GSB followed by the printed bill number', () {
      expect(saleScanCode('011226001'), 'GSB011226001');
      expect(parseSaleScanToken('gSb 0112 26001'), '011226001');
      expect(looksLikeSaleScanToken('GSB011226001'), isTrue);
      expect(parseSaleScanToken('GSB011226001'), '011226001');
    });

    test('product barcodes and short codes are not sale scan tokens', () {
      expect(parseSaleScanToken('8901234567891'), isNull);
      expect(parseSaleScanToken('GSB12345678'), isNull);
      expect(parseSaleScanToken('GSBX11226001'), isNull);
      expect(looksLikeSaleScanToken('8901234567891'), isFalse);
    });

    test(
      'billReference prefers the printed number and falls back to the id',
      () {
        expect(billReference('12345678-abcd', '011226001'), '011226001');
        expect(billReference('12345678-abcd', null), '12345678');
        expect(billReference('12345678-abcd', '  '), '12345678');
      },
    );
  });

  group('Bill and BillSummary', () {
    final DateTime soldAt = DateTime(2026, 12, 1, 10);

    test('old constructors keep their defaults', () {
      final Bill bill = Bill(
        id: 'sale-1',
        outletName: 'Main Road',
        soldAt: soldAt,
        totalPaise: 100000,
        lines: const <BillLine>[],
      );
      final BillSummary summary = BillSummary(
        id: 'sale-1',
        outletName: 'Main Road',
        soldAt: soldAt,
        totalPaise: 100000,
        items: 1,
      );

      expect(bill.paymentStatus, BillPaymentStatus.paid);
      expect(bill.outstandingPaise, 0);
      expect(bill.paidPaise, 100000);
      expect(bill.reference, 'sale-1');
      expect(summary.paymentStatus, BillPaymentStatus.paid);
      expect(summary.outstandingPaise, 0);
      expect(summary.paidPaise, 100000);
    });

    test(
      'a credit bill carries its customer, number and outstanding amount',
      () {
        final Bill bill = Bill(
          id: 'sale-12345678',
          billNo: '011226001',
          outletName: 'Main Road',
          soldAt: soldAt,
          totalPaise: 300000,
          customerName: 'Rohan Mehta',
          paymentStatus: BillPaymentStatus.partiallyPaid,
          outstandingPaise: 120000,
          lines: const <BillLine>[],
        );

        expect(bill.reference, '011226001');
        expect(bill.customerName, 'Rohan Mehta');
        expect(bill.paymentStatus, BillPaymentStatus.partiallyPaid);
        expect(bill.outstandingPaise, 120000);
        expect(bill.paidPaise, 180000);
      },
    );

    test('a summary row maps the same extra fields', () {
      final BillSummary summary = BillSummary(
        id: 'sale-12345678',
        billNo: '011226001',
        outletName: 'Main Road',
        soldAt: soldAt,
        totalPaise: 300000,
        items: 2,
        customerName: 'Rohan Mehta',
        paymentStatus: BillPaymentStatus.pending,
        outstandingPaise: 300000,
      );

      expect(summary.reference, '011226001');
      expect(summary.customerName, 'Rohan Mehta');
      expect(summary.paymentStatus, BillPaymentStatus.pending);
      expect(summary.paidPaise, 0);
    });
  });

  group('SaleActivity', () {
    test('keeps the payment details, defaulting to paid', () {
      final SaleActivity old = SaleActivity(
        saleId: 'sale-1',
        at: DateTime(2026, 12, 1),
        actorName: 'Asha Patel',
        outletName: 'Main Road',
        totalPaise: 50000,
        items: 1,
        productNames: const <String>['Lamp'],
      );
      expect(old.paymentStatus, BillPaymentStatus.paid);
      expect(old.outstandingPaise, 0);
      expect(old.billNo, isNull);
      expect(old.customerName, isNull);
      expect(old.isSettled, isTrue);

      final SaleActivity credit = SaleActivity(
        saleId: 'sale-2',
        at: DateTime(2026, 12, 2),
        actorName: 'Asha Patel',
        outletName: 'Main Road',
        totalPaise: 50000,
        items: 1,
        productNames: const <String>['Lamp'],
        billNo: '021226001',
        customerName: 'Priya Shah',
        paymentStatus: BillPaymentStatus.partiallyPaid,
        outstandingPaise: 20000,
      );
      expect(credit.reference, '021226001');
      expect(credit.customerName, 'Priya Shah');
      expect(credit.paymentStatus, BillPaymentStatus.partiallyPaid);
      expect(credit.outstandingPaise, 20000);
      expect(credit.isSettled, isFalse);
    });
  });

  group('Customer and CustomerBill', () {
    test('initials and outstanding flag follow the name and balance', () {
      const Customer customer = Customer(
        id: 'c1',
        businessId: 'b1',
        name: 'Rohan Mehta',
        active: true,
        outstandingPaise: 75000,
        openBillCount: 1,
      );
      expect(customer.initials, 'RM');
      expect(customer.hasOutstanding, isTrue);
      expect(customer.phone, isNull);
    });

    test('a customer bill exposes its reference and status', () {
      final CustomerBill bill = CustomerBill(
        saleId: 'sale-0002',
        billNo: '301126001',
        soldAt: DateTime(2026, 11, 30),
        outletName: 'Station Road',
        totalPaise: 275000,
        paidPaise: 200000,
        outstandingPaise: 75000,
        paymentStatus: BillPaymentStatus.partiallyPaid,
      );
      expect(bill.reference, '301126001');
      expect(bill.cancelled, isFalse);
      expect(bill.settled, isFalse);
    });
  });

  group('suppliers and purchases', () {
    test('SupplierBalance and Supplier are the same shape', () {
      const Supplier supplier = Supplier(
        id: 'sup1',
        businessId: 'b1',
        name: 'Meridian Wholesale',
        active: true,
        outstandingPaise: 250000,
        billCount: 1,
      );
      expect(supplier, isA<SupplierBalance>());
      expect(supplier.initials, 'MW');
      expect(supplier.hasOutstanding, isTrue);
    });

    test('PurchaseLineDraft serialises for record_purchase', () {
      const PurchaseLineDraft line = PurchaseLineDraft(
        productId: 'p1',
        outletId: 'o1',
        qty: 2.5,
        unitCostPaise: 4000,
      );
      expect(line.lineTotalPaise, 10000);
      expect(line.toJson(), <String, Object?>{
        'product_id': 'p1',
        'outlet_id': 'o1',
        'qty': 2.5,
        'unit_cost_paise': 4000,
      });
    });

    test('PurchaseStatus parses and labels the purchase states', () {
      expect(PurchaseStatus.parse('pending'), PurchaseStatus.pending);
      expect(PurchaseStatus.parse('unpaid'), PurchaseStatus.pending);
      expect(PurchaseStatus.parse('partial'), PurchaseStatus.partiallyPaid);
      expect(PurchaseStatus.parse('partly_paid'), PurchaseStatus.partiallyPaid);
      expect(PurchaseStatus.parse('partlypaid'), PurchaseStatus.partiallyPaid);
      expect(PurchaseStatus.parse('paid'), PurchaseStatus.paid);
      expect(PurchaseStatus.parse('voided'), PurchaseStatus.voided);
      expect(PurchaseStatus.parse('something_new'), PurchaseStatus.pending);
      expect(PurchaseStatus.partiallyPaid.label, 'Partially paid');
    });

    test('isOverdue compares calendar days, so due today is not overdue', () {
      final PurchaseBalance purchase = PurchaseBalance(
        id: 'pur-due',
        businessId: 'b1',
        supplierId: 'sup1',
        supplierName: 'Meridian Wholesale',
        purchasedAt: DateTime(2026, 11, 25),
        dueDate: DateTime(2026, 12, 10),
        totalPaise: 400000,
        paidPaise: 150000,
        balancePaise: 250000,
        status: 'partly_paid',
      );
      expect(purchase.isOverdue(DateTime(2026, 12, 10, 0, 1)), isFalse);
      expect(purchase.isOverdue(DateTime(2026, 12, 10, 23, 59)), isFalse);
      expect(purchase.isOverdue(DateTime(2026, 12, 11, 0, 1)), isTrue);
    });

    test('payment method labels never expose raw lower-case tokens', () {
      expect(paymentMethodLabel('cash'), 'Cash');
      expect(paymentMethodLabel('upi'), 'UPI');
      expect(paymentMethodLabel('card'), 'Card');
      expect(paymentMethodLabel('bank'), 'Bank');
      expect(paymentMethodLabel('other'), 'Other');
      expect(paymentMethodLabel('credit'), 'Udhaar');
      expect(paymentMethodLabel('Cash'), 'Cash');
      expect(paymentMethodLabel(null), 'Cash');
    });

    test('customer bills sort newest first in the repository order', () {
      CustomerBill bill(String id, DateTime at) => CustomerBill(
        saleId: id,
        billNo: id,
        soldAt: at,
        outletName: 'Main Road',
        totalPaise: 1000,
        paidPaise: 0,
        outstandingPaise: 1000,
      );
      final List<CustomerBill> sorted = sortCustomerBillsNewestFirst(
        <CustomerBill>[
          bill('old', DateTime(2026, 12, 1)),
          bill('new', DateTime(2026, 12, 3)),
          bill('mid', DateTime(2026, 12, 2)),
        ],
      );
      expect(sorted.map((CustomerBill b) => b.saleId), <String>[
        'new',
        'mid',
        'old',
      ]);
    });

    test('a credit bill with a payment is marked as having one', () {
      Bill bill({
        String? method = 'credit',
        int total = 100000,
        int outstanding = 40000,
      }) => Bill(
        id: 'sale-1',
        outletName: 'Main Road',
        soldAt: DateTime(2026, 12, 1),
        totalPaise: total,
        paymentMethod: method,
        outstandingPaise: outstanding,
        lines: const <BillLine>[],
      );
      expect(bill().hasRecordedPayment, isTrue);
      expect(bill(outstanding: 100000).hasRecordedPayment, isFalse);
      expect(bill(method: 'cash').hasRecordedPayment, isFalse);
      expect(bill(method: null).hasRecordedPayment, isFalse);
    });

    test('PurchaseBalance reads status, balance and overdue', () {
      final PurchaseBalance purchase = PurchaseBalance(
        id: 'pur-1',
        businessId: 'b1',
        supplierId: 'sup1',
        supplierName: 'Meridian Wholesale',
        invoiceNo: 'MW-2041',
        purchasedAt: DateTime(2026, 11, 25),
        dueDate: DateTime(2026, 12, 10),
        totalPaise: 400000,
        paidPaise: 150000,
        balancePaise: 250000,
        status: 'partially_paid',
      );
      expect(purchase.paymentStatus, PurchaseStatus.partiallyPaid);
      expect(purchase.statusLabel, 'Partially paid');
      expect(purchase.isOpen, isTrue);
      expect(purchase.isVoided, isFalse);
      expect(purchase.reference, 'MW-2041');
      expect(purchase.isOverdue(DateTime(2026, 12, 11)), isTrue);
      expect(purchase.isOverdue(DateTime(2026, 12, 9)), isFalse);
    });

    test('a voided purchase is never open or overdue', () {
      final PurchaseBalance purchase = PurchaseBalance(
        id: 'pur-2',
        businessId: 'b1',
        supplierId: 'sup1',
        supplierName: 'Meridian Wholesale',
        purchasedAt: DateTime(2026, 11, 25),
        dueDate: DateTime(2026, 12, 10),
        totalPaise: 400000,
        paidPaise: 0,
        balancePaise: 400000,
        status: 'voided',
        voidedAt: DateTime(2026, 11, 26),
      );
      expect(purchase.paymentStatus, PurchaseStatus.voided);
      expect(purchase.isOpen, isFalse);
      expect(purchase.isOverdue(DateTime(2027, 1, 1)), isFalse);
    });
  });

  group('Expense', () {
    test('ExpenseStatus parses and marks only pending as decidable', () {
      expect(ExpenseStatus.parse('pending'), ExpenseStatus.pending);
      expect(ExpenseStatus.parse('approved'), ExpenseStatus.approved);
      expect(ExpenseStatus.parse('rejected'), ExpenseStatus.rejected);
      expect(ExpenseStatus.parse('declined'), ExpenseStatus.rejected);
      expect(ExpenseStatus.parse('voided'), ExpenseStatus.voided);
      expect(ExpenseStatus.pending.isDecidable, isTrue);
      expect(ExpenseStatus.approved.isDecidable, isFalse);
      expect(ExpenseStatus.voided.isVoided, isTrue);
    });

    test('expense defaults and outlet resolution', () {
      final Expense expense = Expense(
        id: 'exp1',
        businessId: 'b1',
        outletId: 'o1',
        category: 'Utilities',
        amountPaise: 185000,
        paidFrom: 'cash',
        incurredOn: DateTime(2026, 11, 29),
        createdAt: DateTime(2026, 11, 29, 18, 30),
      );
      expect(expense.payee, '');
      expect(expense.note, '');
      expect(expense.status, ExpenseStatus.pending);
      expect(expense.isPending, isTrue);
      expect(
        expense.resolvedOutletName(<String, String>{'o1': 'Main Road'}),
        'Main Road',
      );
      expect(expense.resolvedOutletName(<String, String>{}), isNull);
    });

    test('ExpenseDraft carries the form fields', () {
      const ExpenseDraft draft = ExpenseDraft(
        amountPaise: 5000,
        category: 'Travel',
        paidFrom: 'cash',
        payee: 'Auto',
        note: 'Delivery',
      );
      expect(draft.amountPaise, 5000);
      expect(draft.category, 'Travel');
      expect(draft.outletId, isNull);
      expect(draft.incurredOn, isNull);
    });
  });

  group('finance permissions', () {
    test('employees take customer payments, add suppliers, record purchases and expenses; owners decide', () {
      expect(
        can(BusinessRole.employee, BusinessAction.manageCustomers),
        isTrue,
      );
      expect(can(BusinessRole.employee, BusinessAction.createSupplier), isTrue);
      expect(can(BusinessRole.employee, BusinessAction.recordPurchase), isTrue);
      expect(can(BusinessRole.employee, BusinessAction.recordExpense), isTrue);
      expect(
        can(BusinessRole.employee, BusinessAction.manageSuppliers),
        isFalse,
      );
      expect(
        can(BusinessRole.employee, BusinessAction.decideExpenses),
        isFalse,
      );
      expect(can(BusinessRole.owner, BusinessAction.createSupplier), isTrue);
      expect(can(BusinessRole.owner, BusinessAction.recordPurchase), isTrue);
      expect(can(BusinessRole.owner, BusinessAction.manageSuppliers), isTrue);
      expect(can(BusinessRole.owner, BusinessAction.decideExpenses), isTrue);
    });
  });
}
