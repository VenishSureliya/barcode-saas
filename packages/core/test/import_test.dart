import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

CsvSheet _sheet(String csv) => parseCsv(csv);

Product _product({
  String id = 'p1',
  String name = 'Basalt Keyboard',
  String unit = 'pc',
  String? barcode = '0123',
  String? category,
  int costPaise = 420000,
  int pricePaise = 650000,
  double reorderPoint = 12,
}) => Product(
  id: id,
  businessId: 'b1',
  name: name,
  unit: unit,
  barcode: barcode,
  category: category,
  costPaise: costPaise,
  pricePaise: pricePaise,
  reorderPoint: reorderPoint,
  active: true,
);

const List<Outlet> _outlets = <Outlet>[
  Outlet(id: 'o1', businessId: 'b1', name: 'Main Road', active: true),
  Outlet(id: 'o2', businessId: 'b1', name: 'Station Road', active: true),
];

void main() {
  group('parseCsv', () {
    test('quoted commas and line breaks survive', () {
      final CsvSheet sheet = _sheet(
        'name,unit,cost\r\n'
        '"Lamp, large",pc,"1,200.50"\r\n'
        '"Two\nlines",pc,10',
      );

      expect(sheet.rows, hasLength(2));
      expect(sheet.rows.first.value('name'), 'Lamp, large');
      expect(sheet.rows.first.value('cost'), '1,200.50');
      expect(sheet.rows.last.value('name'), 'Two\nlines');
    });

    test('a BOM is ignored and headers are normalised', () {
      final CsvSheet sheet = _sheet(
        '\uFEFFProduct Name, Unit ,Reorder Point\nMug,pc,4',
      );

      expect(sheet.headers, contains('product_name'));
      expect(sheet.headers, contains('unit'));
      expect(sheet.rows.single.value('product_name'), 'Mug');
    });

    test('an unclosed quote is a format error, not a silent row', () {
      expect(
        () => _sheet('name,unit\n"Lamp,pc'),
        throwsA(isA<FormatException>()),
      );
    });

    test('a header needs a name column', () {
      expect(
        () => planImport(
          sheet: _sheet('unit,cost\npc,10'),
          products: const <Product>[],
          outlets: _outlets,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('planImport', () {
    test('matches a barcode before a name and updates only what changed', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'barcode,name,unit,cost,price,reorder\n'
          '0123,Renamed Keyboard,pc,4200,7000,12',
        ),
        products: <Product>[_product()],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.action, ImportAction.update);
      expect(line.existing!.id, 'p1');
      expect(line.name, 'Renamed Keyboard');
      expect(line.pricePaise, 700000);
      expect(plan.updates, 1);
      expect(plan.creates, 0);
    });

    test('creates a new product and turns opening stock into a movement', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,unit,cost,price,reorder,opening_qty,outlet\n'
          'Paper Cups,kg,45,90,6,12,Station Road',
        ),
        products: <Product>[],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.action, ImportAction.create);
      expect(line.outletId, 'o2');
      expect(line.openingQty, 12);
      expect(line.costPaise, 4500);
      expect(plan.creates, 1);
      expect(plan.stockMoves, 1);
      expect(plan.openingUnits, 12);
      expect(line.toRow(), containsPair('opening_qty', 12));
      expect(line.toRow(), containsPair('outlet_id', 'o2'));
      expect(line.toRow().containsKey('product_id'), isFalse);
    });

    test('the default outlet is used when the file does not name one', () {
      final ImportPlan plan = planImport(
        sheet: _sheet('name,opening_qty\nMug,3'),
        products: <Product>[],
        outlets: _outlets,
        defaultOutletId: 'o1',
      );

      expect(plan.lines.single.outletId, 'o1');
    });

    test('rupees and paise columns both end in paise', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,cost,price,cost_paise,price_paise\n'
          'Mug,"₹1,200.50",2000,120050,200000',
        ),
        products: <Product>[],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.costPaise, 120050);
      expect(line.pricePaise, 200000);
    });

    test('an untouched product is not rewritten', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'barcode,name,unit,cost,price,reorder\n'
          '0123,Basalt Keyboard,pc,4200,6500,12',
        ),
        products: <Product>[_product()],
        outlets: _outlets,
      );

      expect(plan.lines.single.action, ImportAction.unchanged);
      expect(plan.canApply, isFalse);
    });

    test('optional pricing columns calculate both prices from the method', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,unit,pricing_method,mrp,gst,selling_discount,purchasing_discount\n'
          'Soap,pc,discount,100,18,50,65',
        ),
        products: <Product>[],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.pricing.method, PricingMethod.discount);
      expect(line.pricing.mrpPaise, 10000);
      expect(line.pricing.gstPercentage, 18);
      expect(line.pricePaise, 5900);
      expect(line.costPaise, 4130);
      expect(line.toRow(), containsPair('pricing_method', 'discount'));
      expect(line.toRow(), containsPair('selling_discount_percentage', 50));
    });

    test('a legacy file keeps its direct price as margin at 0 % GST', () {
      final ImportPlan plan = planImport(
        sheet: _sheet('name,cost,price\nMug,40,90'),
        products: <Product>[],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.pricing.method, PricingMethod.margin);
      expect(line.pricing.mrpPaise, 9000);
      expect(line.pricing.gstPercentage, 0);
      expect(line.pricing.marginPercentage, 0);
      expect(line.pricePaise, 9000);
      expect(line.costPaise, 4000);
    });

    test('a pricing row with percentages outside range is reported', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,pricing_method,mrp,gst,selling_discount,purchasing_discount\n'
          'Soap,discount,100,18,120,65',
        ),
        products: <Product>[],
        outlets: _outlets,
      );

      expect(plan.lines, isEmpty);
      expect(
        plan.problems.single.message,
        'Selling discount must be between 0 and 100.',
      );
    });

    test('a file without a barcode column keeps the stored barcode', () {
      final ImportPlan plan = planImport(
        sheet: _sheet('name,price\nBasalt Keyboard,7000'),
        products: <Product>[_product()],
        outlets: _outlets,
      );

      final ImportLine line = plan.lines.single;
      expect(line.action, ImportAction.update);
      expect(line.barcode, '0123');
      expect(line.toRow(), containsPair('barcode', '0123'));
    });

    test('opening stock on an existing product is refused, not doubled', () {
      final ImportPlan plan = planImport(
        sheet: _sheet('barcode,name,opening_qty\n0123,Basalt Keyboard,5'),
        products: <Product>[_product()],
        outlets: _outlets,
      );

      expect(plan.lines, isEmpty);
      expect(plan.problems.single.message, contains('only for a new product'));
      expect(plan.canApply, isFalse);
    });

    test('a duplicate in the file is reported on the later line', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,barcode,opening_qty\n'
          'Mug,999,1\n'
          'Mug,,1',
        ),
        products: <Product>[],
        outlets: _outlets,
        defaultOutletId: 'o1',
      );

      expect(plan.lines, hasLength(1));
      expect(plan.problems.single.line, 3);
      expect(
        plan.problems.single.message,
        contains('already appears on line 2'),
      );
    });

    test('a row without a name or a bad number is reported and skipped', () {
      final ImportPlan plan = planImport(
        sheet: _sheet(
          'name,cost\n'
          ',,10\n'
          'Mug,not a number',
        ),
        products: <Product>[],
        outlets: _outlets,
      );

      expect(plan.lines, isEmpty);
      expect(plan.problems, hasLength(2));
      expect(plan.problems.first.message, contains('name'));
      expect(plan.problems.last.message, contains('cost'));
    });

    test('a quantity without an outlet to put it in is refused', () {
      final ImportPlan plan = planImport(
        sheet: _sheet('name,opening_qty\nMug,2'),
        products: <Product>[],
        outlets: _outlets,
      );

      expect(plan.problems.single.message, contains('outlet'));
      expect(plan.canApply, isFalse);
    });
  });
}
