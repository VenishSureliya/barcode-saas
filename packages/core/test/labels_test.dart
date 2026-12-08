import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

Product _product({
  required String id,
  required String name,
  String? barcode = '0123',
  String? category,
  bool active = true,
  int pricePaise = 100000,
}) => Product(
  id: id,
  businessId: 'b1',
  name: name,
  unit: 'pc',
  barcode: barcode,
  category: category,
  costPaise: 50000,
  pricePaise: pricePaise,
  reorderPoint: 4,
  active: active,
);

void main() {
  group('canPrintBarcode', () {
    test('accepts the printable ASCII a supplier prints', () {
      expect(canPrintBarcode('0123456789012'), isTrue);
      expect(canPrintBarcode('SKU-ABC 12'), isTrue);
    });

    test('refuses a missing, blank or non-ASCII code', () {
      expect(canPrintBarcode(null), isFalse);
      expect(canPrintBarcode(''), isFalse);
      expect(canPrintBarcode('   '), isFalse);
      expect(canPrintBarcode('₹1200'), isFalse);
      expect(canPrintBarcode('Mug\tlarge'), isFalse);
      expect(canPrintBarcode('A' * 81), isFalse);
    });
  });

  group('planLabels', () {
    test('includes only active, barcoded, ever-stocked products', () {
      final LabelPlan plan = planLabels(
        products: <Product>[
          _product(id: 'p1', name: 'Basalt Keyboard'),
          _product(id: 'p2', name: 'Solstice Lamp'),
          _product(id: 'p3', name: 'Paper Cups', barcode: null),
          _product(id: 'p4', name: 'Old Fan', active: false),
          _product(id: 'p5', name: 'Rug', barcode: '₹12'),
        ],
        stockedProductIds: <String>{'p1', 'p3', 'p4', 'p5'},
      );

      expect(plan.products.map((Product p) => p.id), <String>['p1']);
      expect(plan.notStocked, 1);
      expect(plan.noBarcode, 2);
      expect(plan.inactive, 1);
      expect(plan.count, 1);
      expect(plan.sheets, 1);
    });

    test('a category narrows the sheet and is not counted as a refusal', () {
      final List<Product> products = <Product>[
        _product(id: 'p1', name: 'Mug', category: 'Kitchen'),
        _product(id: 'p2', name: 'Lamp', category: 'Lighting'),
        _product(id: 'p3', name: 'Plate', category: 'Kitchen'),
      ];
      final Set<String> stocked = <String>{'p1', 'p2', 'p3'};

      final LabelPlan all = planLabels(
        products: products,
        stockedProductIds: stocked,
      );
      final LabelPlan kitchen = planLabels(
        products: products,
        stockedProductIds: stocked,
        category: 'Kitchen',
      );

      expect(all.count, 3);
      expect(kitchen.count, 2);
      expect(kitchen.products.map((Product p) => p.name), <String>[
        'Mug',
        'Plate',
      ]);
      expect(kitchen.notStocked, 0);
      expect(kitchen.noBarcode, 0);
    });

    test('labels are sorted by name and fill A4 sheets of 24', () {
      final List<Product> products = <Product>[
        for (int i = 0; i < 25; i++)
          _product(
            id: 'p$i',
            name: 'Item ${(25 - i).toString().padLeft(2, '0')}',
          ),
      ];
      final LabelPlan plan = planLabels(
        products: products,
        stockedProductIds: products.map((Product p) => p.id).toSet(),
      );

      expect(plan.count, 25);
      expect(plan.sheets, 2);
      expect(plan.onLastSheet, 1);
      expect(plan.pages, hasLength(2));
      expect(plan.pages.first, hasLength(labelsPerSheet));
      expect(plan.pages.last, hasLength(1));
      expect(plan.products.first.name, 'Item 01');
      expect(plan.products.last.name, 'Item 25');
    });

    test('an empty plan needs no sheet', () {
      final LabelPlan plan = planLabels(
        products: const <Product>[],
        stockedProductIds: const <String>{},
      );

      expect(plan.isEmpty, isTrue);
      expect(plan.sheets, 0);
      expect(plan.pages, isEmpty);
    });
  });
}
