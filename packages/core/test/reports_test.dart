import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

Product _product({
  required String id,
  required String name,
  int costPaise = 10000,
  int pricePaise = 15000,
  String? category,
  bool active = true,
  DateTime? createdAt,
}) => Product(
  id: id,
  businessId: 'b1',
  name: name,
  unit: 'pc',
  category: category,
  costPaise: costPaise,
  pricePaise: pricePaise,
  reorderPoint: 2,
  active: active,
  createdAt: createdAt,
);

StockLevel _level(String productId, String outletId, double qty) =>
    StockLevel(productId: productId, outletId: outletId, qty: qty);

void main() {
  group('stockByProduct', () {
    test('adds outlets and never lets one negative shelf hide another', () {
      final Map<String, double> stock = stockByProduct(
        products: <Product>[
          _product(id: 'p1', name: 'Mug'),
          _product(id: 'p2', name: 'Lamp'),
        ],
        levels: <StockLevel>[
          _level('p1', 'o1', 4),
          _level('p1', 'o2', -2),
          _level('p2', 'o1', -3),
          _level('p9', 'o1', 50),
        ],
      );

      // Outlet two is oversold by two, which is still nothing on its shelf.
      expect(stock['p1'], 4);
      expect(stock['p2'], 0);
      expect(stock.containsKey('p9'), isFalse);
    });
  });

  group('valueStock', () {
    test('prices the same units at cost and at list', () {
      final StockValue value = valueStock(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', costPaise: 10000, pricePaise: 15000),
          _product(id: 'p2', name: 'Lamp', costPaise: 50000, pricePaise: 60000),
        ],
        levels: <StockLevel>[_level('p1', 'o1', 3), _level('p2', 'o1', 2)],
      );

      expect(value.qty, 5);
      expect(value.costPaise, 130000);
      expect(value.listPaise, 165000);
      expect(value.marginPaise, 35000);
    });

    test('an empty shelf is worth nothing and has no margin rate', () {
      final StockValue value = valueStock(
        products: const <Product>[],
        levels: const <StockLevel>[],
      );

      expect(value.qty, 0);
      expect(value.costPaise, 0);
      expect(value.listPaise, 0);
      expect(value.marginRate, 0);
    });
  });

  group('valueByCategory', () {
    test('groups at both values and names the uncategorised pile', () {
      final List<CategoryValue> rows = valueByCategory(
        products: <Product>[
          _product(
            id: 'p1',
            name: 'Mug',
            category: 'Kitchen',
            costPaise: 10000,
            pricePaise: 15000,
          ),
          _product(
            id: 'p2',
            name: 'Plate',
            category: 'Kitchen',
            costPaise: 20000,
            pricePaise: 25000,
          ),
          _product(
            id: 'p3',
            name: 'Lamp',
            category: 'Lighting',
            costPaise: 50000,
            pricePaise: 60000,
          ),
          _product(id: 'p4', name: 'Clip', costPaise: 1000, pricePaise: 2000),
        ],
        levels: <StockLevel>[
          _level('p1', 'o1', 2),
          _level('p2', 'o1', 1),
          _level('p3', 'o1', 1),
          _level('p4', 'o1', 10),
        ],
      );

      expect(rows.map((CategoryValue row) => row.category), <String>[
        'Lighting',
        'Kitchen',
        uncategorised,
      ]);
      expect(rows.first.listPaise, 60000);
      final CategoryValue kitchen = rows[1];
      expect(kitchen.costPaise, 40000);
      expect(kitchen.listPaise, 55000);
      expect(kitchen.qty, 3);
      expect(rows.last.listPaise, 20000);
    });

    test('a category with nothing on hand is not listed', () {
      final List<CategoryValue> rows = valueByCategory(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', category: 'Kitchen'),
        ],
        levels: <StockLevel>[_level('p1', 'o1', 0)],
      );

      expect(rows, isEmpty);
    });
  });

  group('deadStock', () {
    final DateTime now = DateTime(2026, 12, 8);

    test('is stock that has not sold inside the window', () {
      final List<DeadStockItem> items = deadStock(
        products: <Product>[
          _product(id: 'p1', name: 'Mug', createdAt: DateTime(2025, 1, 1)),
          _product(id: 'p2', name: 'Lamp', createdAt: DateTime(2025, 1, 1)),
          _product(id: 'p3', name: 'Fan', createdAt: DateTime(2025, 1, 1)),
        ],
        levels: <StockLevel>[
          _level('p1', 'o1', 4),
          _level('p2', 'o1', 2),
          _level('p3', 'o1', 9),
        ],
        lastSold: <String, DateTime>{
          'p1': now.subtract(const Duration(days: 3)),
          'p2': now.subtract(const Duration(days: 45)),
        },
        days: 30,
        now: now,
      );

      // The fan has never sold, so it is the oldest problem and first by value.
      expect(items.map((DeadStockItem item) => item.product.id), <String>[
        'p3',
        'p2',
      ]);
      expect(items.first.lastSoldAt, isNull);
      expect(items.first.costPaise, 90000);
    });

    test('a new product is not dead before it has had a chance', () {
      final List<DeadStockItem> items = deadStock(
        products: <Product>[
          _product(
            id: 'p1',
            name: 'Mug',
            createdAt: now.subtract(const Duration(days: 4)),
          ),
        ],
        levels: <StockLevel>[_level('p1', 'o1', 12)],
        lastSold: const <String, DateTime>{},
        days: 30,
        now: now,
      );

      expect(items, isEmpty);
    });

    test('sold out, negative and inactive products are not dead stock', () {
      final List<DeadStockItem> items = deadStock(
        products: <Product>[
          _product(id: 'p1', name: 'Sold out', createdAt: DateTime(2025, 1, 1)),
          _product(id: 'p2', name: 'Oversold', createdAt: DateTime(2025, 1, 1)),
          _product(
            id: 'p3',
            name: 'Retired',
            active: false,
            createdAt: DateTime(2025, 1, 1),
          ),
        ],
        levels: <StockLevel>[
          _level('p1', 'o1', 0),
          _level('p2', 'o1', -3),
          _level('p3', 'o1', 8),
        ],
        lastSold: const <String, DateTime>{},
        days: 30,
        now: now,
      );

      expect(items, isEmpty);
    });

    test('the window is a choice, and a shorter one finds more', () {
      final List<Product> products = <Product>[
        _product(id: 'p1', name: 'Mug', createdAt: DateTime(2025, 1, 1)),
      ];
      final List<StockLevel> levels = <StockLevel>[_level('p1', 'o1', 4)];
      final Map<String, DateTime> lastSold = <String, DateTime>{
        'p1': now.subtract(const Duration(days: 20)),
      };

      expect(
        deadStock(
          products: products,
          levels: levels,
          lastSold: lastSold,
          days: 30,
          now: now,
        ),
        isEmpty,
      );
      expect(
        deadStock(
          products: products,
          levels: levels,
          lastSold: lastSold,
          days: 14,
          now: now,
        ),
        hasLength(1),
      );
    });
  });
}
