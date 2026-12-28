import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

StockLedgerEntry _entry({
  String id = 'm1',
  DateTime? at,
  double qty = 1,
  String kind = 'sale',
}) => StockLedgerEntry(
  id: id,
  productName: 'Basalt 65% Keyboard',
  unit: 'pc',
  outletId: 'o1',
  outletName: 'Main Road',
  kind: kind,
  qty: qty,
  createdAt: at ?? DateTime(2026, 12, 8, 9, 30),
);

void main() {
  group('groupLedgerByDay', () {
    test('an empty ledger has no days', () {
      expect(groupLedgerByDay(const <StockLedgerEntry>[]), isEmpty);
    });

    test('keeps one heading per calendar day, in the order it was read', () {
      final List<StockLedgerEntry> entries = <StockLedgerEntry>[
        _entry(id: 'a', at: DateTime(2026, 12, 8, 18, 5)),
        _entry(id: 'b', at: DateTime(2026, 12, 8, 9, 30)),
        _entry(id: 'c', at: DateTime(2026, 12, 7, 23, 59)),
      ];

      final List<StockLedgerDay> days = groupLedgerByDay(entries);

      expect(days, hasLength(2));
      expect(days.first.day, DateTime(2026, 12, 8));
      expect(
        days.first.entries.map((StockLedgerEntry entry) => entry.id),
        <String>['a', 'b'],
      );
      expect(days.last.day, DateTime(2026, 12, 7));
      expect(days.last.entries.single.id, 'c');
    });

    test('one midnight apart is two days, not one', () {
      final List<StockLedgerEntry> entries = <StockLedgerEntry>[
        _entry(id: 'late', at: DateTime(2026, 12, 8, 0, 0)),
        _entry(id: 'early', at: DateTime(2026, 12, 7, 23, 59)),
      ];

      final List<StockLedgerDay> days = groupLedgerByDay(entries);

      expect(days, hasLength(2));
      expect(days.first.day, DateTime(2026, 12, 8));
      expect(days.last.day, DateTime(2026, 12, 7));
    });

    test('adds the day up into in and out, each as a positive number', () {
      final List<StockLedgerEntry> entries = <StockLedgerEntry>[
        _entry(id: 'in', qty: 12, kind: 'purchase'),
        _entry(id: 'out', qty: -3, kind: 'sale'),
        _entry(id: 'out2', qty: -2, kind: 'sale'),
      ];

      final StockLedgerDay day = groupLedgerByDay(entries).single;

      expect(day.qtyIn, 12);
      expect(day.qtyOut, 5);
    });

    test('a transfer counts as one in and one out', () {
      final List<StockLedgerEntry> entries = <StockLedgerEntry>[
        _entry(id: 'from', qty: -4, kind: 'transfer_out'),
        _entry(id: 'to', qty: 4, kind: 'transfer_in'),
      ];

      final StockLedgerDay day = groupLedgerByDay(entries).single;

      expect(day.qtyIn, 4);
      expect(day.qtyOut, 4);
    });
  });

  test('a movement knows which way the stock went', () {
    expect(_entry(qty: 0.5).isIn, isTrue);
    expect(_entry(qty: -0.5).isIn, isFalse);
  });

  test('purchase void and return kinds have shop words', () {
    expect(movementLabel('purchase_void'), 'Purchase voided');
    expect(movementLabel('purchase_return'), 'Returned to supplier');
    expect(movementLabel('unknown_kind'), 'Moved');
  });
}
