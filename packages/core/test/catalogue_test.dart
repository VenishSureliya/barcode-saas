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
}
