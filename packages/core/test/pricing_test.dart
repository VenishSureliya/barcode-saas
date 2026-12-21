import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

Product _product({
  required String id,
  required String name,
  int pricePaise = 100000,
  String? category,
  bool active = true,
}) => Product(
  id: id,
  businessId: 'b1',
  name: name,
  unit: 'pc',
  category: category,
  costPaise: 60000,
  pricePaise: pricePaise,
  reorderPoint: 2,
  active: active,
);

void main() {
  group('planPriceChange', () {
    test('moves list price by a percentage and rounds to the rupee', () {
      final PricePlan plan = planPriceChange(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', pricePaise: 154900),
          _product(id: 'p2', name: 'Plate', pricePaise: 9900),
        ],
        percent: 10,
      );

      expect(plan.lines, hasLength(2));
      expect(plan.lines.first.oldPricePaise, 154900);
      expect(plan.lines.first.newPricePaise, 170400);
      expect(plan.lines.last.newPricePaise, 10900);
      expect(plan.lines.first.deltaPaise, 15500);
    });

    test('a decrease never prices a product at zero', () {
      final PricePlan plan = planPriceChange(
        products: <Product>[_product(id: 'p1', name: 'Mug', pricePaise: 300)],
        percent: -90,
      );

      expect(plan.lines.single.newPricePaise, 100);
    });

    test('a category narrows the plan and inactive products stay out', () {
      final PricePlan plan = planPriceChange(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', category: 'Kitchen'),
          _product(id: 'p2', name: 'Plate', category: 'Kitchen'),
          _product(id: 'p3', name: 'Lamp', category: 'Lighting'),
          _product(id: 'p4', name: 'Old Fan', active: false),
        ],
        percent: 5,
        category: 'Kitchen',
      );

      expect(plan.lines.map((PricePlanLine line) => line.product.id), <String>[
        'p1',
        'p2',
      ]);
    });

    test('an unchanged price is counted but not written', () {
      final PricePlan plan = planPriceChange(
        products: <Product>[_product(id: 'p1', name: 'Mug')],
        percent: 0,
      );

      expect(plan.lines, isEmpty);
      expect(plan.skipped, 1);
      expect(plan.isEmpty, isTrue);
    });

    test('a big round-to keeps prices on a familiar step', () {
      final PricePlan plan = planPriceChange(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', pricePaise: 123400),
        ],
        percent: 10,
        roundToPaise: 5000,
      );

      // ₹1,234 + 10 % = ₹1,357.40, which steps to ₹1,350 not ₹1,357.
      expect(plan.lines.single.newPricePaise, 135000);
    });

    test('a configured product scales MRP and recalculates its price', () {
      final Product configured = Product(
        id: 'p1',
        businessId: 'b1',
        name: 'Tea',
        unit: 'pack',
        costPaise: 7000,
        pricePaise: 14160,
        reorderPoint: 2,
        active: true,
        pricing: const PricingConfig.margin(
          mrpPaise: 10000,
          gstPercentage: 18,
          marginPercentage: 20,
        ),
      );
      final PricePlan plan = planPriceChange(
        products: <Product>[configured],
        percent: 10,
      );

      // MRP ₹100 + 10 % = ₹110; 110 × 1.20 × 1.18 = ₹155.76.
      expect(plan.lines.single.product.pricingConfig.mrpPaise, 10000);
      expect(plan.lines.single.oldPricePaise, 14160);
      expect(plan.lines.single.newPricePaise, 15576);
    });
  });

  group('PriceChange', () {
    test('reads a price move as a percentage of the old price', () {
      final PriceChange change = PriceChange(
        id: 'c1',
        productName: 'Mug',
        oldPricePaise: 100000,
        newPricePaise: 120000,
        oldCostPaise: 60000,
        newCostPaise: 60000,
        changedAt: DateTime(2026, 12, 1),
      );

      expect(change.priceDeltaPaise, 20000);
      expect(change.pricePercent, 20);
      expect(change.priceChanged, isTrue);
      expect(change.costChanged, isFalse);
    });

    test('a change from a free price has no percentage to state', () {
      final PriceChange change = PriceChange(
        id: 'c1',
        productName: 'Sample',
        oldPricePaise: 0,
        newPricePaise: 5000,
        oldCostPaise: 0,
        newCostPaise: 0,
        changedAt: DateTime(2026, 12, 1),
      );

      expect(change.pricePercent, isNull);
    });
  });

  group('groupPriceChangesByDay', () {
    test('keeps the query order and starts a new day at midnight', () {
      PriceChange change(String id, DateTime at) => PriceChange(
        id: id,
        productName: 'Mug',
        oldPricePaise: 100000,
        newPricePaise: 120000,
        oldCostPaise: 60000,
        newCostPaise: 60000,
        changedAt: at,
      );

      final List<PriceChangeDay> days = groupPriceChangesByDay(<PriceChange>[
        change('c1', DateTime(2026, 12, 8, 18)),
        change('c2', DateTime(2026, 12, 8, 9)),
        change('c3', DateTime(2026, 12, 7, 22)),
      ]);

      expect(days, hasLength(2));
      expect(days.first.day, DateTime(2026, 12, 8));
      expect(days.first.changes.map((PriceChange c) => c.id), <String>[
        'c1',
        'c2',
      ]);
      expect(days.first.priceMoves, 2);
      expect(days.first.hasCostMoves, isFalse);
      expect(days.last.day, DateTime(2026, 12, 7));
    });
  });

  group('roundToStep', () {
    test('rounds to the nearest step and never below one step', () {
      expect(roundToStep(123400, 100), 123400);
      expect(roundToStep(123450, 100), 123500);
      expect(roundToStep(10, 100), 100);
      expect(roundToStep(0, 100), 100);
    });
  });
}
