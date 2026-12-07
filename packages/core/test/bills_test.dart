import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

BillLine _line({
  String name = 'Solstice Desk Lamp',
  String unit = 'pc',
  double qty = 2,
  int unitPricePaise = 150000,
  int unitCostPaise = 90000,
}) => BillLine(
  productName: name,
  unit: unit,
  qty: qty,
  unitPricePaise: unitPricePaise,
  unitCostPaise: unitCostPaise,
);

Bill _bill({
  int totalPaise = 300000,
  List<BillLine>? lines,
}) => Bill(
  id: 'sale-0001',
  outletName: 'Main Road',
  soldAt: DateTime(2026, 12, 8, 10, 30),
  totalPaise: totalPaise,
  lines: lines ?? <BillLine>[_line()],
);

void main() {
  group('BillLine', () {
    test('a line is quantity times the price that applied', () {
      expect(_line(qty: 2.5, unitPricePaise: 1000).totalPaise, 2500);
    });

    test('margin is what the line kept, not the list price', () {
      final BillLine line = _line(
        qty: 3,
        unitPricePaise: 50000,
        unitCostPaise: 20000,
      );

      expect(line.costPaise, 60000);
      expect(line.marginPaise, 90000);
    });
  });

  group('Bill', () {
    test('items adds fractional quantities across lines', () {
      final Bill bill = _bill(
        lines: <BillLine>[
          _line(qty: 1.5),
          _line(qty: 0.5),
        ],
      );

      expect(bill.items, 2);
    });

    test('the stored total is the bill, even when it differs from the lines', () {
      // A discount was given at the till: the sale row is what was charged.
      final Bill bill = _bill(
        totalPaise: 250000,
        lines: <BillLine>[_line()],
      );

      expect(bill.linesTotalPaise, 300000);
      expect(bill.totalPaise, 250000);
    });

    test('margin is measured against the stored total', () {
      final Bill bill = _bill(
        totalPaise: 250000,
        lines: <BillLine>[
          _line(qty: 2, unitPricePaise: 150000, unitCostPaise: 90000),
        ],
      );

      expect(bill.costPaise, 180000);
      expect(bill.marginPaise, 70000);
    });

    test('a reprint keeps the price and cost copied onto the line', () {
      // The catalogue price today is irrelevant: the line carries its own.
      final Bill bill = _bill(
        lines: <BillLine>[
          _line(qty: 1, unitPricePaise: 12345, unitCostPaise: 6789),
        ],
      );

      expect(bill.lines.single.unitPricePaise, 12345);
      expect(bill.lines.single.unitCostPaise, 6789);
    });

    test('a short id is the first eight characters, or all of it', () {
      expect(shortSaleId('12345678-abcd'), '12345678');
      expect(shortSaleId('abc'), 'abc');
    });
  });
}
