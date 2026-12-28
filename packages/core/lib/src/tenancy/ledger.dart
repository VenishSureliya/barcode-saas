/// The stock ledger: every movement the business has recorded, as a reader
/// sees it.
///
/// The table stores ids; this is the resolved shape a screen needs. Names and
/// units come from the catalogue at read time, so a row never needs a second
/// lookup and a product renamed later is still read under its current name.
library;

/// Reading a stored movement kind in the shopkeeper's words.
///
/// The database records a fixed vocabulary; the screen should not show the
/// column value. Unknown kinds stay generic rather than leaking a snake_case
/// token into the UI.
String movementLabel(String kind) => switch (kind) {
  'purchase' => 'Received',
  'return' => 'Returned',
  'waste' => 'Damaged or lost',
  'adjustment' => 'Adjusted',
  'sale' => 'Sold',
  'transfer_in' => 'Received from another outlet',
  'transfer_out' => 'Sent to another outlet',
  'purchase_void' => 'Purchase voided',
  'purchase_return' => 'Returned to supplier',
  _ => 'Moved',
};

/// One stock movement with the names it refers to.
class StockLedgerEntry {
  const StockLedgerEntry({
    required this.id,
    required this.productName,
    required this.unit,
    required this.outletId,
    required this.outletName,
    required this.kind,
    required this.qty,
    required this.createdAt,
    this.actorName,
    this.note,
  });

  final String id;
  final String productName;
  final String unit;
  final String outletId;
  final String outletName;

  /// The stored kind: sale, purchase, return, adjustment, waste, transfer_in,
  /// transfer_out.
  final String kind;

  /// Positive brings stock in, negative takes it out.
  final double qty;

  final DateTime createdAt;

  /// Null when the reader is not allowed to see who did it. The database hides
  /// a colleague's profile from anyone who is not an owner, and the ledger
  /// shows a dash rather than inventing a name.
  final String? actorName;

  final String? note;

  bool get isIn => qty > 0;
}

/// One calendar day of movements, newest first inside the day.
class StockLedgerDay {
  const StockLedgerDay({required this.day, required this.entries});

  /// Local midnight of the day.
  final DateTime day;

  final List<StockLedgerEntry> entries;

  /// Units that came in, as a positive number.
  double get qtyIn => entries
      .where((StockLedgerEntry entry) => entry.qty > 0)
      .fold(0, (double sum, StockLedgerEntry entry) => sum + entry.qty);

  /// Units that went out, as a positive number.
  double get qtyOut => entries
      .where((StockLedgerEntry entry) => entry.qty < 0)
      .fold(0, (double sum, StockLedgerEntry entry) => sum - entry.qty);
}

/// Splits a newest-first ledger into days, keeping both the day and the row
/// order the query returned.
///
/// A ledger is read top-down, so this must never sort: the caller has already
/// ordered by time, and grouping is only a heading.
List<StockLedgerDay> groupLedgerByDay(Iterable<StockLedgerEntry> entries) {
  final Map<DateTime, List<StockLedgerEntry>> byDay =
      <DateTime, List<StockLedgerEntry>>{};
  final List<DateTime> order = <DateTime>[];

  for (final StockLedgerEntry entry in entries) {
    final DateTime day = DateTime(
      entry.createdAt.year,
      entry.createdAt.month,
      entry.createdAt.day,
    );
    final List<StockLedgerEntry>? existing = byDay[day];
    if (existing == null) {
      byDay[day] = <StockLedgerEntry>[entry];
      order.add(day);
    } else {
      existing.add(entry);
    }
  }

  return <StockLedgerDay>[
    for (final DateTime day in order)
      StockLedgerDay(day: day, entries: byDay[day]!),
  ];
}
