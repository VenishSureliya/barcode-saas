import 'package:app_core/app_core.dart';
import 'package:app_shared/src/tenancy/tenancy_repository.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';

/// The preview's shop, which has to behave enough like the real one that a
/// confirmation shown on screen is the truth.
void main() {
  test('a saved product joins the catalogue', () async {
    final DemoStore store = DemoStore();

    final String id = await store.createProduct(
      businessId: demoBusinessId,
      draft: const ProductDraft(
        name: 'Paper Cups',
        unit: 'pack',
        costPaise: 12000,
        pricePaise: 18000,
        reorderPoint: 4,
      ),
    );

    expect(
      (await store.products(demoBusinessId)).map((p) => p.name),
      contains('Paper Cups'),
    );
    expect(id, isNotEmpty);
  });

  test('a sale takes stock and lands in the history', () async {
    final DemoStore store = DemoStore();
    final DateTime now = DateTime.now();

    await store.recordSale(
      businessId: demoBusinessId,
      outletId: demoOutletId,
      lines: const <SaleLineDraft>[
        SaleLineDraft(productId: 'p2', qty: 2, unitPricePaise: 150000),
      ],
      paymentMethod: 'Cash',
    );

    final double onHand = (await store.stockLevels(demoBusinessId))
        .where(
          (level) => level.productId == 'p2' && level.outletId == demoOutletId,
        )
        .fold<double>(0, (double sum, level) => sum + level.qty);
    // The demo shelf held three lamps.
    expect(onHand, 1);

    final List<BillSummary> history = await store.billHistory(
      businessId: demoBusinessId,
      since: now.subtract(const Duration(minutes: 5)),
      until: now.add(const Duration(minutes: 5)),
    );
    expect(history, hasLength(1));
    expect(history.single.totalPaise, 300000);
    expect(history.single.items, 2);
  });

  test(
    'a movement is what the ledger and the product page read back',
    () async {
      final DemoStore store = DemoStore();
      final DateTime now = DateTime.now();

      await store.recordStock(
        businessId: demoBusinessId,
        outletId: demoSecondOutletId,
        productId: 'p1',
        kind: 'purchase',
        qty: 5,
        note: 'Opening delivery',
      );

      final double onHand = (await store.stockLevels(demoBusinessId))
          .where(
            (level) =>
                level.productId == 'p1' && level.outletId == demoSecondOutletId,
          )
          .fold<double>(0, (double sum, level) => sum + level.qty);
      expect(onHand, 5);

      final List<StockLedgerEntry> ledger = await store.stockLedger(
        businessId: demoBusinessId,
        since: now.subtract(const Duration(minutes: 5)),
        until: now.add(const Duration(minutes: 5)),
      );
      expect(ledger.single.productName, 'Basalt 65% Keyboard');
      expect(ledger.single.qty, 5);
      expect(ledger.single.note, 'Opening delivery');

      final List<StockMovement> movements = await store.stockMovements('p1');
      expect(movements.single.qty, 5);
    },
  );

  test('an approval is applied and leaves the queue', () async {
    final DemoStore store = DemoStore(
      changes: <ChangeRequest>[
        ChangeRequest(
          id: 'r1',
          businessId: demoBusinessId,
          kind: ChangeKind.add,
          payload: <String, Object?>{'name': 'Paper Cups', 'unit': 'kg'},
          requestedBy: 'someone',
          status: RequestStatus.pending,
          requestedAt: DateTime(2026, 12, 7, 10),
        ),
      ],
    );

    expect(await store.changeRequests(demoBusinessId), hasLength(1));

    await store.decideChange('r1', approve: true);

    expect(await store.changeRequests(demoBusinessId), isEmpty);
    expect(
      (await store.products(demoBusinessId)).map((p) => p.name),
      contains('Paper Cups'),
    );
  });
}
