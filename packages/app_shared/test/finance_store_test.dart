import 'package:app_core/app_core.dart';
import 'package:app_shared/src/tenancy/tenancy_repository.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';

const SaleLineDraft _oneLamp = SaleLineDraft(
  productId: 'p2',
  qty: 1,
  unitPricePaise: 150000,
);

void main() {
  group('DemoStore bill numbers', () {
    test('assigns a daily sequence and resets it on the next day', () async {
      DateTime now = DateTime(2026, 12, 28, 10);
      final DemoStore store = DemoStore(clock: () => now);

      final String first = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[_oneLamp],
        paymentMethod: 'cash',
      );
      final String second = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[_oneLamp],
        paymentMethod: 'cash',
      );
      expect((await store.bill(first)).billNo, '281226001');
      expect((await store.bill(second)).billNo, '281226002');

      now = DateTime(2026, 12, 29, 9);
      final String nextDay = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[_oneLamp],
        paymentMethod: 'cash',
      );
      expect((await store.bill(nextDay)).billNo, '291226001');

      expect(
        await store.saleIdByBillNumber(
          businessId: demoBusinessId,
          billNo: ' 291226001 ',
        ),
        nextDay,
      );
      expect(
        await store.saleIdByBillNumber(
          businessId: demoBusinessId,
          billNo: '999999999',
        ),
        isNull,
      );
    });

    test(
      'a client request id repeats the same sale instead of ringing it twice',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final String first = await store.recordSale(
          businessId: demoBusinessId,
          outletId: demoOutletId,
          lines: const <SaleLineDraft>[_oneLamp],
          paymentMethod: 'cash',
          clientRequestId: 'req-1',
        );
        final String second = await store.recordSale(
          businessId: demoBusinessId,
          outletId: demoOutletId,
          lines: const <SaleLineDraft>[_oneLamp],
          paymentMethod: 'cash',
          clientRequestId: 'req-1',
        );
        expect(second, first);
        final List<BillSummary> history = await store.billHistory(
          businessId: demoBusinessId,
          since: DateTime(2026, 12, 28),
          until: DateTime(2026, 12, 30),
        );
        expect(history, hasLength(1));
      },
    );
  });

  group('DemoStore credit sales and customer payments', () {
    test(
      'a credit sale requires a customer and keeps the deposit as paid',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final String customerId = await store.createCustomer(
          businessId: demoBusinessId,
          name: 'Test Customer',
          phone: '9999999999',
        );

        await expectLater(
          store.recordSale(
            businessId: demoBusinessId,
            outletId: demoOutletId,
            lines: const <SaleLineDraft>[_oneLamp],
            paymentMethod: 'credit',
          ),
          throwsA(isA<TenancyFailure>()),
        );

        final String saleId = await store.recordSale(
          businessId: demoBusinessId,
          outletId: demoOutletId,
          lines: const <SaleLineDraft>[_oneLamp],
          paymentMethod: 'credit',
          customerId: customerId,
          amountPaidPaise: 50000,
        );
        final Bill bill = await store.bill(saleId);
        expect(bill.customerName, 'Test Customer');
        expect(bill.paymentStatus, BillPaymentStatus.partiallyPaid);
        expect(bill.outstandingPaise, 100000);
        expect(bill.paidPaise, 50000);

        final Customer customer = (await store.customers(demoBusinessId))
            .singleWhere((Customer item) => item.id == customerId);
        expect(customer.outstandingPaise, 100000);
        expect(customer.openBillCount, 1);
        expect(customer.oldestDueAt, DateTime(2026, 12, 28, 10));
      },
    );

    test(
      'a deposit larger than the bill is refused before stock moves',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final String customerId = await store.createCustomer(
          businessId: demoBusinessId,
          name: 'Test Customer',
        );
        final double before = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);

        await expectLater(
          store.recordSale(
            businessId: demoBusinessId,
            outletId: demoOutletId,
            lines: const <SaleLineDraft>[_oneLamp],
            paymentMethod: 'credit',
            customerId: customerId,
            amountPaidPaise: 200000,
          ),
          throwsA(isA<TenancyFailure>()),
        );
        // A deposit equal to the bill is also refused; credit must leave a
        // balance due.
        await expectLater(
          store.recordSale(
            businessId: demoBusinessId,
            outletId: demoOutletId,
            lines: const <SaleLineDraft>[_oneLamp],
            paymentMethod: 'credit',
            customerId: customerId,
            amountPaidPaise: 150000,
          ),
          throwsA(isA<TenancyFailure>()),
        );
        final double after = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
        expect(after, before);
      },
    );

    test(
      'customer payments settle oldest bills first and then part-pay',
      () async {
        DateTime now = DateTime(2026, 12, 20, 10);
        final DemoStore store = DemoStore(clock: () => now);
        final String customerId = await store.createCustomer(
          businessId: demoBusinessId,
          name: 'FIFO Customer',
        );
        final String oldest = await store.recordSale(
          businessId: demoBusinessId,
          outletId: demoOutletId,
          lines: const <SaleLineDraft>[_oneLamp],
          paymentMethod: 'credit',
          customerId: customerId,
        );
        now = DateTime(2026, 12, 21, 10);
        final String newer = await store.recordSale(
          businessId: demoBusinessId,
          outletId: demoOutletId,
          lines: const <SaleLineDraft>[_oneLamp],
          paymentMethod: 'credit',
          customerId: customerId,
        );

        await store.recordCustomerPayment(
          businessId: demoBusinessId,
          customerId: customerId,
          amountPaise: 200000,
          method: 'cash',
          outletId: demoOutletId,
        );

        final Bill paidOldest = await store.bill(oldest);
        final Bill partNewer = await store.bill(newer);
        expect(paidOldest.paymentStatus, BillPaymentStatus.paid);
        expect(paidOldest.outstandingPaise, 0);
        expect(partNewer.paymentStatus, BillPaymentStatus.partiallyPaid);
        expect(partNewer.outstandingPaise, 100000);

        final List<CustomerBill> bills = await store.customerBills(customerId);
        expect(bills, hasLength(2));
        expect(bills.first.saleId, newer);
        expect(bills.first.outstandingPaise, 100000);

        await expectLater(
          store.recordCustomerPayment(
            businessId: demoBusinessId,
            customerId: customerId,
            amountPaise: 100001,
            method: 'cash',
            outletId: demoOutletId,
          ),
          throwsA(isA<TenancyFailure>()),
        );
        expect((await store.bill(newer)).outstandingPaise, 100000);

        await store.recordCustomerPayment(
          businessId: demoBusinessId,
          customerId: customerId,
          amountPaise: 100000,
          method: 'upi',
          outletId: demoOutletId,
          saleId: newer,
        );
        expect((await store.bill(newer)).paymentStatus, BillPaymentStatus.paid);
        final Customer customer = (await store.customers(demoBusinessId))
            .singleWhere((Customer item) => item.id == customerId);
        expect(customer.outstandingPaise, 0);
        expect(customer.openBillCount, 0);
      },
    );

    test('the seeded customer pays down the demo part-paid bill', () async {
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      expect(
        (await store.customers(demoBusinessId))
            .singleWhere((Customer c) => c.id == 'c-0001')
            .outstandingPaise,
        75000,
      );
      await store.recordCustomerPayment(
        businessId: demoBusinessId,
        customerId: 'c-0001',
        amountPaise: 75000,
        method: 'cash',
        outletId: demoOutletId,
      );
      final Bill bill = await store.bill('sale-0002');
      expect(bill.paymentStatus, BillPaymentStatus.paid);
      expect(bill.outstandingPaise, 0);
      expect((await store.bill('sale-0002')).reference, '301126001');
    });
  });

  test(
    'a credit sale with a payment cannot be cancelled until adjusted',
    () async {
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      final String customerId = await store.createCustomer(
        businessId: demoBusinessId,
        name: 'Part Paid Customer',
      );
      final String paidSaleId = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[_oneLamp],
        paymentMethod: 'credit',
        customerId: customerId,
        amountPaidPaise: 50000,
      );
      await expectLater(
        store.cancelSale(paidSaleId),
        throwsA(
          isA<TenancyFailure>().having(
            (TenancyFailure e) => e.message,
            'message',
            contains('payment recorded'),
          ),
        ),
      );
      expect((await store.bill(paidSaleId)).cancelled, isFalse);

      final String unpaidSaleId = await store.recordSale(
        businessId: demoBusinessId,
        outletId: demoOutletId,
        lines: const <SaleLineDraft>[_oneLamp],
        paymentMethod: 'credit',
        customerId: customerId,
      );
      await store.cancelSale(unpaidSaleId);
      expect((await store.bill(unpaidSaleId)).cancelled, isTrue);
    },
  );

  group('DemoStore suppliers and purchases', () {
    test(
      'a purchase on credit receives stock and a payment settles it',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final String supplierId = await store.createSupplier(
          businessId: demoBusinessId,
          name: 'New Supplier',
          phone: '9000000000',
        );
        final double before = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);

        final String purchaseId = await store.recordPurchase(
          businessId: demoBusinessId,
          supplierId: supplierId,
          lines: const <PurchaseLineDraft>[
            PurchaseLineDraft(
              productId: 'p2',
              outletId: demoOutletId,
              qty: 4,
              unitCostPaise: 80000,
            ),
          ],
          invoiceNo: 'NS-1',
          adjustmentPaise: 5000,
        );

        PurchaseBalance purchase = (await store.purchaseBalances(
          demoBusinessId,
        )).singleWhere((PurchaseBalance item) => item.id == purchaseId);
        expect(purchase.totalPaise, 325000);
        expect(purchase.paidPaise, 0);
        expect(purchase.balancePaise, 325000);
        expect(purchase.status, 'pending');

        final double after = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
        expect(after, before + 4);

        SupplierBalance supplier = (await store.suppliers(demoBusinessId))
            .singleWhere((SupplierBalance item) => item.id == supplierId);
        expect(supplier.outstandingPaise, 325000);
        expect(supplier.billCount, 1);

        final String paymentId = await store.recordSupplierPayment(
          purchaseId: purchaseId,
          amountPaise: 100000,
          method: 'cash',
        );
        purchase = (await store.purchaseBalances(demoBusinessId))
            .singleWhere((PurchaseBalance item) => item.id == purchaseId);
        expect(purchase.balancePaise, 225000);
        expect(purchase.status, 'partially_paid');

        await expectLater(
          store.recordSupplierPayment(
            purchaseId: purchaseId,
            amountPaise: 225001,
            method: 'cash',
          ),
          throwsA(isA<TenancyFailure>()),
        );

        await store.recordSupplierPayment(
          purchaseId: purchaseId,
          amountPaise: 225000,
          method: 'upi',
        );
        purchase = (await store.purchaseBalances(demoBusinessId))
            .singleWhere((PurchaseBalance item) => item.id == purchaseId);
        expect(purchase.status, 'paid');
        expect(purchase.balancePaise, 0);
        supplier = (await store.suppliers(demoBusinessId))
            .singleWhere((SupplierBalance item) => item.id == supplierId);
        expect(supplier.outstandingPaise, 0);
        expect(supplier.billCount, 0);

        await store.voidSupplierPayment(paymentId);
        purchase = (await store.purchaseBalances(demoBusinessId))
            .singleWhere((PurchaseBalance item) => item.id == purchaseId);
        expect(purchase.balancePaise, 100000);
        expect(purchase.status, 'partially_paid');
      },
    );

    test(
      'voiding a purchase removes its balance and reverses its stock',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final double before = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
        final String purchaseId = await store.recordPurchase(
          businessId: demoBusinessId,
          supplierId: 'sup-0001',
          lines: const <PurchaseLineDraft>[
            PurchaseLineDraft(
              productId: 'p2',
              outletId: demoOutletId,
              qty: 2,
              unitCostPaise: 80000,
            ),
          ],
        );
        expect(
          (await store.suppliers(demoBusinessId))
              .singleWhere((SupplierBalance item) => item.id == 'sup-0001')
              .outstandingPaise,
          250000 + 160000,
        );

        await store.voidPurchase(purchaseId, reason: 'Wrong invoice');
        final PurchaseBalance purchase = (await store.purchaseBalances(
          demoBusinessId,
        )).singleWhere((PurchaseBalance item) => item.id == purchaseId);
        expect(purchase.status, 'voided');
        expect(purchase.voidedAt, isNotNull);
        expect(purchase.isOpen, isFalse);

        final double after = (await store.stockLevels(demoBusinessId))
            .where(
              (StockLevel level) =>
                  level.productId == 'p2' && level.outletId == demoOutletId,
            )
            .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
        expect(after, before);
        expect(
          store.ledgerList.any(
            (StockLedgerEntry entry) =>
                entry.kind == 'purchase_void' &&
                entry.qty == -2 &&
                entry.note == 'Purchase voided: Wrong invoice',
          ),
          isTrue,
        );
      },
    );

    test('a purchase with a live payment cannot be voided', () async {
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      final String purchaseId = await store.recordPurchase(
        businessId: demoBusinessId,
        supplierId: 'sup-0002',
        lines: const <PurchaseLineDraft>[
          PurchaseLineDraft(
            productId: 'p2',
            outletId: demoOutletId,
            qty: 1,
            unitCostPaise: 80000,
          ),
        ],
        paidNowPaise: 80000,
      );
      await expectLater(
        store.voidPurchase(purchaseId, reason: 'Wrong invoice'),
        throwsA(
          isA<TenancyFailure>().having(
            (TenancyFailure e) => e.message,
            'message',
            contains('Void the live payments'),
          ),
        ),
      );
      final PurchaseBalance purchase = (await store.purchaseBalances(
        demoBusinessId,
      )).singleWhere((PurchaseBalance item) => item.id == purchaseId);
      expect(purchase.status, 'paid');
      expect(purchase.isVoided, isFalse);
      expect(
        store.ledgerList.any(
          (StockLedgerEntry entry) => entry.kind == 'purchase_void',
        ),
        isFalse,
      );
    });
  });

  group('DemoStore expenses', () {
    test(
      'an owner expense is auto-approved and can be voided, not decided again',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final int initialCount = (await store.expenses(demoBusinessId)).length;

        final String expenseId = await store.createExpense(
          businessId: demoBusinessId,
          amountPaise: 42000,
          category: 'Packing',
          paidFrom: 'cash',
          outletId: demoOutletId,
          payee: 'Sharma Stationery',
          note: 'Carry bags',
        );

        Expense expense = (await store.expenses(demoBusinessId))
            .singleWhere((Expense item) => item.id == expenseId);
        expect((await store.expenses(demoBusinessId)).length, initialCount + 1);
        expect(expense.status, ExpenseStatus.approved);
        expect(expense.outletName, 'Main Road');
        expect(expense.createdByName, demoSession.fullName);
        expect(expense.incurredOn, DateTime(2026, 12, 28));
        expect(expense.decidedBy, isNotNull);
        expect(expense.decidedAt, isNotNull);

        await expectLater(
          store.decideExpense(expenseId, approve: false),
          throwsA(isA<TenancyFailure>()),
        );

        await store.voidExpense(expenseId, reason: 'Duplicate');
        expense = (await store.expenses(demoBusinessId))
            .singleWhere((Expense item) => item.id == expenseId);
        expect(expense.status, ExpenseStatus.voided);
        expect(expense.voidReason, 'Duplicate');
        expect(expense.isVoided, isTrue);

        await expectLater(
          store.voidExpense(expenseId),
          throwsA(isA<TenancyFailure>()),
        );
      },
    );

    test(
      'an employee expense waits for approval and only approved ones void',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
          role: BusinessRole.employee,
        );
        final String expenseId = await store.createExpense(
          businessId: demoBusinessId,
          amountPaise: 10000,
          category: 'Travel',
          paidFrom: 'cash',
        );
        Expense expense = (await store.expenses(demoBusinessId))
            .singleWhere((Expense item) => item.id == expenseId);
        expect(expense.status, ExpenseStatus.pending);
        expect(expense.decidedAt, isNull);

        // An employee cannot decide or void; an owner cannot void a pending
        // expense, only reject or approve it.
        await expectLater(
          store.decideExpense(expenseId, approve: true),
          throwsA(isA<TenancyFailure>()),
        );
        store.role = BusinessRole.owner;
        await expectLater(
          store.voidExpense(expenseId),
          throwsA(
            isA<TenancyFailure>().having(
              (TenancyFailure e) => e.message,
              'message',
              contains('approved expense'),
            ),
          ),
        );
        await store.decideExpense(expenseId, approve: false, note: 'Personal');
        expense = (await store.expenses(demoBusinessId))
            .singleWhere((Expense item) => item.id == expenseId);
        expect(expense.status, ExpenseStatus.rejected);
        expect(expense.decisionNote, 'Personal');
      },
    );

    test('expenses are not silently capped at 200 rows', () async {
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      for (int i = 0; i < 205; i++) {
        await store.createExpense(
          businessId: demoBusinessId,
          amountPaise: 100,
          category: 'Travel',
          paidFrom: 'cash',
          clientRequestId: 'bulk-exp-$i',
        );
      }
      expect(
        (await store.expenses(demoBusinessId)).length,
        greaterThanOrEqualTo(205),
      );
    });

    test(
      'a client request id does not create the same expense twice',
      () async {
        final DemoStore store = DemoStore(
          clock: () => DateTime(2026, 12, 28, 10),
        );
        final String first = await store.createExpense(
          businessId: demoBusinessId,
          amountPaise: 10000,
          category: 'Travel',
          paidFrom: 'cash',
          clientRequestId: 'exp-req-1',
        );
        final String second = await store.createExpense(
          businessId: demoBusinessId,
          amountPaise: 10000,
          category: 'Travel',
          paidFrom: 'cash',
          clientRequestId: 'exp-req-1',
        );
        expect(second, first);
        expect(
          (await store.expenses(demoBusinessId))
              .where((Expense item) => item.id == first),
          hasLength(1),
        );
      },
    );
  });

  group('DemoStore idempotent money writes', () {
    test('customer payment retry returns the same payment once', () async {
      final DemoStore store = DemoStore();
      final String first = await store.recordCustomerPayment(
        businessId: demoBusinessId,
        customerId: 'c-0001',
        amountPaise: 25000,
        method: 'cash',
        outletId: demoOutletId,
        clientRequestId: 'cp-req-1',
      );
      final String second = await store.recordCustomerPayment(
        businessId: demoBusinessId,
        customerId: 'c-0001',
        amountPaise: 25000,
        method: 'cash',
        outletId: demoOutletId,
        clientRequestId: 'cp-req-1',
      );
      expect(second, first);
      expect(
        (await store.customers(demoBusinessId))
            .singleWhere((Customer c) => c.id == 'c-0001')
            .outstandingPaise,
        50000,
      );
    });

    test('supplier payment retry returns the same payment once', () async {
      final DemoStore store = DemoStore();
      final String first = await store.recordSupplierPayment(
        purchaseId: 'pur-0001',
        amountPaise: 100000,
        method: 'cash',
        clientRequestId: 'sp-req-1',
      );
      final String second = await store.recordSupplierPayment(
        purchaseId: 'pur-0001',
        amountPaise: 100000,
        method: 'cash',
        clientRequestId: 'sp-req-1',
      );
      expect(second, first);
      expect(
        (await store.purchaseBalances(demoBusinessId))
            .singleWhere((PurchaseBalance p) => p.id == 'pur-0001')
            .balancePaise,
        150000,
      );
    });

    test('purchase retry returns the same purchase and stock once', () async {
      final DemoStore store = DemoStore(
        clock: () => DateTime(2026, 12, 28, 10),
      );
      Future<double> stock() async => (await store.stockLevels(demoBusinessId))
          .where(
            (StockLevel level) =>
                level.productId == 'p2' && level.outletId == demoOutletId,
          )
          .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);
      final double before = await stock();
      final String first = await store.recordPurchase(
        businessId: demoBusinessId,
        supplierId: 'sup-0001',
        lines: const <PurchaseLineDraft>[
          PurchaseLineDraft(
            productId: 'p2',
            outletId: demoOutletId,
            qty: 2,
            unitCostPaise: 80000,
          ),
        ],
        clientRequestId: 'pur-req-1',
      );
      final String second = await store.recordPurchase(
        businessId: demoBusinessId,
        supplierId: 'sup-0001',
        lines: const <PurchaseLineDraft>[
          PurchaseLineDraft(
            productId: 'p2',
            outletId: demoOutletId,
            qty: 2,
            unitCostPaise: 80000,
          ),
        ],
        clientRequestId: 'pur-req-1',
      );
      expect(second, first);
      expect(await stock(), before + 2);
    });
  });
}
