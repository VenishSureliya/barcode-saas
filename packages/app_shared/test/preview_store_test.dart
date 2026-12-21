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
      draft: ProductDraft(
        name: 'Paper Cups',
        unit: 'pack',
        pricing: const PricingConfig.margin(
          mrpPaise: 18000,
          gstPercentage: 0,
          marginPercentage: 0,
        ),
        manualPurchaseCostPaise: 12000,
        reorderPoint: 4,
      ),
    );

    expect(
      (await store.products(demoBusinessId)).map((p) => p.name),
      contains('Paper Cups'),
    );
    expect(id, isNotEmpty);
  });

  test('discount pricing is saved with both calculated prices', () async {
    final DemoStore store = DemoStore();
    final String id = await store.createProduct(
      businessId: demoBusinessId,
      draft: ProductDraft(
        name: 'Soap',
        unit: 'pc',
        pricing: const PricingConfig.discount(
          mrpPaise: 10000,
          gstPercentage: 18,
          sellingDiscountPercentage: 50,
          purchasingDiscountPercentage: 65,
        ),
        reorderPoint: 2,
      ),
    );

    final Product product = (await store.products(demoBusinessId))
        .singleWhere((Product item) => item.id == id);
    expect(product.pricePaise, 5900);
    expect(product.costPaise, 4130);
    expect(product.pricingConfig.method, PricingMethod.discount);
    expect(product.pricingConfig.sellingDiscountPercentage, 50);
    expect(product.pricingConfig.purchasingDiscountPercentage, 65);
  });

  test(
    'reopening a product keeps its configuration and can change it',
    () async {
      final DemoStore store = DemoStore();
      final String id = await store.createProduct(
        businessId: demoBusinessId,
        draft: ProductDraft(
          name: 'Tea',
          unit: 'pack',
          pricing: const PricingConfig.margin(
            mrpPaise: 10000,
            gstPercentage: 18,
            marginPercentage: 20,
          ),
          manualPurchaseCostPaise: 7000,
          reorderPoint: 3,
        ),
      );

      await store.updateProduct(
        id,
        ProductDraft(
          name: 'Tea',
          unit: 'pack',
          pricing: const PricingConfig.discount(
            mrpPaise: 10000,
            gstPercentage: 18,
            sellingDiscountPercentage: 50,
            purchasingDiscountPercentage: 65,
          ),
          reorderPoint: 3,
        ),
      );

      final Product product = (await store.products(demoBusinessId))
          .singleWhere((Product item) => item.id == id);
      expect(product.pricePaise, 5900);
      expect(product.costPaise, 4130);
      expect(product.pricingConfig.method, PricingMethod.discount);
      expect(product.pricingConfig.marginPercentage, isNull);
    },
  );

  test(
    'bulk price update scales MRP and recalculates the selling price',
    () async {
      final DemoStore store = DemoStore();
      await store.createProduct(
        businessId: demoBusinessId,
        draft: ProductDraft(
          name: 'Rice',
          unit: 'kg',
          pricing: const PricingConfig.margin(
            mrpPaise: 10000,
            gstPercentage: 18,
            marginPercentage: 20,
          ),
          manualPurchaseCostPaise: 7000,
          reorderPoint: 4,
        ),
      );

      final int moved = await store.bulkUpdatePrices(
        businessId: demoBusinessId,
        percent: 10,
        roundToPaise: 100,
      );
      expect(moved, greaterThanOrEqualTo(1));

      final Product rice = (await store.products(demoBusinessId))
          .singleWhere((Product item) => item.name == 'Rice');
      expect(rice.pricingConfig.mrpPaise, 11000);
      expect(rice.pricePaise, 15576); // 11000 * 1.20 * 1.18
      expect(rice.costPaise, 7000);
    },
  );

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
