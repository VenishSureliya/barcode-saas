import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

Product _product({
  String id = 'p1',
  String name = 'Solstice Desk Lamp',
  String unit = 'pc',
  int costPaise = 90000,
  double reorderPoint = 20,
  bool active = true,
}) => Product(
  id: id,
  businessId: 'b1',
  name: name,
  unit: unit,
  costPaise: costPaise,
  pricePaise: 150000,
  reorderPoint: reorderPoint,
  active: active,
);

void main() {
  group('suggestedOrderQty', () {
    test('orders the shortfall back to the line', () {
      expect(suggestedOrderQty(onHand: 3, reorderPoint: 20), 17);
    });

    test('an empty shelf orders the whole reorder point', () {
      expect(suggestedOrderQty(onHand: 0, reorderPoint: 20), 20);
    });

    test('never suggests zero: a low line needs at least one', () {
      // On the line itself, the shortfall is zero, but the row is there
      // because something has to be ordered.
      expect(suggestedOrderQty(onHand: 20, reorderPoint: 20), 1);
    });

    test('a fractional unit keeps its fraction instead of rounding up', () {
      expect(suggestedOrderQty(onHand: 2.5, reorderPoint: 10), 7.5);
    });

    test('a product that is not low needs nothing', () {
      expect(suggestedOrderQty(onHand: 40, reorderPoint: 20), 0);
    });

    test('no reorder point means no suggestion', () {
      expect(suggestedOrderQty(onHand: 0, reorderPoint: 0), 0);
    });
  });

  group('planRestock', () {
    test('keeps only active products at or below their line, worst first', () {
      final RestockPlan plan = planRestock(
        products: <Product>[
          _product(id: 'a', name: 'Zinc Batteries', reorderPoint: 10),
          _product(id: 'b', name: 'Basalt Keyboard', reorderPoint: 20),
          _product(id: 'c', name: 'Solstice Lamp', reorderPoint: 8),
          _product(id: 'd', name: 'Retired Mug', active: false),
          _product(id: 'e', name: 'No Threshold', reorderPoint: 0),
        ],
        onHand: <String, double>{
          'a': 9,
          'b': 0,
          'c': 8,
          'd': 0,
          'e': 0,
        },
      );

      expect(
        plan.lines.map((RestockLine line) => line.product.id),
        <String>['b', 'c', 'a'],
      );
      expect(
        plan.lines.map((RestockLine line) => line.orderQty),
        <double>[20, 1, 1],
      );
    });

    test('a product with no stock row counts as empty', () {
      final RestockPlan plan = planRestock(
        products: <Product>[_product(reorderPoint: 6)],
        onHand: const <String, double>{},
      );

      expect(plan.lines.single.onHand, 0);
      expect(plan.lines.single.orderQty, 6);
    });

    test('an edited line moves the units and the cost, not the others', () {
      final RestockPlan plan = planRestock(
        products: <Product>[
          _product(id: 'a', name: 'Lamp', costPaise: 90000, reorderPoint: 20),
          _product(id: 'b', name: 'Keyboard', costPaise: 500000),
        ],
        onHand: <String, double>{'a': 3, 'b': 0},
      );

      final RestockPlan edited = plan.withOrder('a', 10);

      expect(edited.lineFor('a')!.orderQty, 10);
      expect(edited.lineFor('b')!.orderQty, 20);
      expect(edited.units, 30);
      expect(edited.costPaise, 10 * 90000 + 20 * 500000);
    });

    test('a line set to zero stays visible but adds nothing to the totals', () {
      final RestockPlan plan = planRestock(
        products: <Product>[_product(costPaise: 1000, reorderPoint: 4)],
        onHand: <String, double>{},
      );

      final RestockPlan edited = plan.withOrder('p1', 0);

      expect(edited.lines, hasLength(1));
      expect(edited.items, 0);
      expect(edited.units, 0);
      expect(edited.costPaise, 0);
      expect(edited.asText(), contains('Nothing to order'));
    });

    test('the text copy names every line, its quantity and the total', () {
      final RestockPlan plan = planRestock(
        products: <Product>[
          _product(
            id: 'a',
            name: 'Lamp',
            unit: 'pc',
            costPaise: 90000,
            reorderPoint: 20,
          ),
          _product(
            id: 'b',
            name: 'Coffee Beans',
            unit: 'kg',
            costPaise: 45000,
            reorderPoint: 10,
          ),
        ],
        onHand: <String, double>{'a': 3, 'b': 8},
      );

      final String text = plan.asText();

      expect(text, contains('2 items · 19 units · ₹16,200 at cost'));
      expect(
        text,
        contains('Lamp — 17 pc (3 on hand, reorder at 20)'),
      );
      expect(
        text,
        contains('Coffee Beans — 2 kg (8 on hand, reorder at 10)'),
      );
    });

    test('an empty plan says so in one line', () {
      final RestockPlan plan = planRestock(
        products: <Product>[_product()],
        onHand: <String, double>{'p1': 50},
      );

      expect(plan.lines, isEmpty);
      expect(plan.items, 0);
      expect(plan.asText(), 'Nothing to order.');
    });
  });
}
