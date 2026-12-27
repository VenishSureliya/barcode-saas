import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

Product _product({
  required String id,
  required String unit,
  String? category,
}) => Product(
  id: id,
  businessId: 'b1',
  name: 'Item $id',
  unit: unit,
  category: category,
  costPaise: 100,
  pricePaise: 200,
  reorderPoint: 1,
  active: true,
);

void main() {
  test('the unit menu offers the catalogue plus the everyday units', () {
    final List<String> units = unitChoices(<Product>[
      _product(id: 'p1', unit: 'pc'),
      _product(id: 'p2', unit: 'kg'),
      _product(id: 'p3', unit: '  '),
    ]);

    expect(units, containsAll(<String>['pc', 'kg', 'box', 'dozen']));
    expect(units, isNot(contains('')));
    // A blank unit on an old row is skipped, not offered as a choice.
    expect(units.where((String unit) => unit == 'pc'), hasLength(1));
  });

  test('one spelling of a unit, and it is the catalogue spelling', () {
    final List<String> units = unitChoices(<Product>[
      _product(id: 'p1', unit: 'Box'),
      _product(id: 'p2', unit: 'box'),
      _product(id: 'p3', unit: 'BOX'),
    ]);

    expect(
      units.where((String unit) => unit.toLowerCase() == 'box'),
      hasLength(1),
    );
    // The first spelling the catalogue used is the one kept.
    expect(units, contains('Box'));
  });

  test('categories come from the products, sorted, without blanks', () {
    final List<String> categories = categoryChoices(<Product>[
      _product(id: 'p1', unit: 'pc', category: 'Lighting'),
      _product(id: 'p2', unit: 'pc', category: 'Desk'),
      _product(id: 'p3', unit: 'pc', category: 'Desk'),
      _product(id: 'p4', unit: 'pc'),
      _product(id: 'p5', unit: 'pc', category: '  '),
    ]);

    expect(categories, <String>['Desk', 'Lighting']);
  });

  test('a catalogue with no categories offers none', () {
    expect(categoryChoices(<Product>[_product(id: 'p1', unit: 'pc')]), isEmpty);
  });

  test('product search matches a name or barcode, ignoring case', () {
    final Product lamp = Product(
      id: 'p2',
      businessId: 'b1',
      name: 'Solstice Desk Lamp',
      barcode: '8901234567891',
      unit: 'pc',
      costPaise: 90000,
      pricePaise: 150000,
      reorderPoint: 20,
      active: true,
    );

    expect(productMatchesQuery(lamp, '  LAMP '), isTrue);
    expect(productMatchesQuery(lamp, '890123'), isTrue);
    expect(productMatchesQuery(lamp, 'keyboard'), isFalse);
    expect(productMatchesQuery(lamp, '   '), isTrue);
    expect(productMatchesQuery(lamp, '---'), isTrue);
  });

  group('word-based catalogue search', () {
    Product item({
      required String id,
      required String name,
      String? barcode,
      String unit = 'pc',
    }) => Product(
      id: id,
      businessId: 'b1',
      name: name,
      barcode: barcode,
      unit: unit,
      costPaise: 100,
      pricePaise: 200,
      reorderPoint: 1,
      active: true,
    );

    final Product pipe = item(
      id: 'pipe',
      name: 'PVC Pipe – 1 inch – 6 m',
      barcode: '8901234567890',
      unit: 'm',
    );
    final Product pipeTwoInch = item(
      id: 'pipe2',
      name: 'PVC Pipe – 2 inch – 6 m',
      barcode: '8901234567899',
      unit: 'm',
    );
    final Product pipeElbow = item(
      id: 'elbow',
      name: 'PVC Pipe Elbow 1 inch',
      barcode: '8909876543210',
    );
    final Product dettol = item(
      id: 'dettol500',
      name: 'Dettol Antiseptic 500 ml',
      barcode: '8901396001234',
      unit: 'ml',
    );
    final Product dettolSmall = item(
      id: 'dettol250',
      name: 'Dettol Antiseptic 250 ml',
      barcode: '8901396001258',
      unit: 'ml',
    );
    final Product lamp = item(
      id: 'lamp',
      name: 'Solstice Desk Lamp',
      barcode: '8901234567891',
    );

    test('matches every word in any order and ignores punctuation', () {
      expect(productMatchesQuery(pipe, 'pvc pipe 1 inch'), isTrue);
      expect(productMatchesQuery(pipe, '1 inch pvc pipe'), isTrue);
      expect(productMatchesQuery(pipe, 'PVC-pipe, 1-INCH'), isTrue);
      expect(productMatchesQuery(dettol, 'dettol 500'), isTrue);
      expect(productMatchesQuery(dettol, '500 dettol'), isTrue);
      expect(productMatchesQuery(lamp, 'lamp desk'), isTrue);
      expect(productMatchesQuery(lamp, 'des'), isTrue);
    });

    test('requires every word, so partial matches are not false positives', () {
      expect(productMatchesQuery(dettol, 'dettol 250'), isFalse);
      expect(productMatchesQuery(dettolSmall, 'dettol 500'), isFalse);
      expect(productMatchesQuery(pipe, 'pvc 2 inch'), isFalse);
      expect(productMatchesQuery(pipeTwoInch, 'pvc 1 inch'), isFalse);
      expect(productMatchesQuery(pipeElbow, 'pvc 6 m'), isFalse);
      expect(productMatchesQuery(lamp, 'lamp keyboard'), isFalse);
      expect(productMatchesQuery(lamp, 'desk lamp 500'), isFalse);
    });

    test('a blank query matches everything and no query matches nothing', () {
      expect(productMatchesQuery(lamp, ''), isTrue);
      expect(productMatchesQuery(lamp, '   '), isTrue);
      expect(productMatchesQuery(lamp, 'zzz'), isFalse);
    });

    test('exact barcode outranks name matches, and prefix outranks middle', () {
      final Product byBarcode = item(
        id: 'barcode',
        name: 'Corner Shop Item',
        barcode: '1234567890',
      );
      final Product byName = item(
        id: 'name',
        name: '1234567890 Premium Sticker',
      );
      final Product starts = item(id: 'starts', name: 'PVC Pipe 1 inch');
      final Product contains = item(
        id: 'contains',
        name: 'Blue PVC Pipe 1 inch',
      );

      expect(
        productSearchScore(byBarcode, '1234567890'),
        greaterThan(productSearchScore(byName, '1234567890')),
      );
      expect(productSearchScore(byName, '1234567890'), greaterThan(0));
      expect(
        productSearchScore(pipe, 'pvc pipe 1'),
        greaterThan(productSearchScore(contains, 'pvc pipe 1')),
      );
      expect(productSearchScore(starts, 'pvc'), greaterThan(0));
      expect(productSearchScore(contains, 'pvc'), greaterThan(0));
      expect(productSearchScore(pipe, 'dettol'), 0);
      expect(productSearchScore(pipe, '   '), greaterThan(0));
    });

    test('exact name and name prefix outrank scattered word matches', () {
      final Product exact = item(id: 'exact', name: 'Dettol 500');
      final Product prefix = item(id: 'prefix', name: 'Dettol 500 ml');
      final Product scattered = item(
        id: 'scattered',
        name: 'Dettol Antiseptic 500 ml',
      );

      final int exactScore = productSearchScore(exact, 'dettol 500');
      final int prefixScore = productSearchScore(prefix, 'dettol 500');
      final int scatteredScore = productSearchScore(scattered, 'dettol 500');

      expect(exactScore, greaterThan(prefixScore));
      expect(prefixScore, greaterThan(scatteredScore));
      expect(scatteredScore, greaterThan(0));
    });
  });
}
