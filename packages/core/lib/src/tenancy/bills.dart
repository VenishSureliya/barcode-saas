/// A recorded sale, as the receipt needs it.
///
/// The sale is a fact: totals, prices and the cost that applied at the time
/// were copied onto the row when it happened. Nothing here is recomputed from
/// today's catalogue, so reprinting an old receipt prints what the customer
/// was actually charged.
library;

/// The part of a sale id a person can read off a receipt.
///
/// A full UUID is not something anyone says on the phone; the first eight
/// characters are enough to find the sale again.
String shortSaleId(String id) => id.length <= 8 ? id : id.substring(0, 8);

/// One line of a recorded sale.
class BillLine {
  const BillLine({
    required this.productName,
    required this.unit,
    required this.qty,
    required this.unitPricePaise,
    required this.unitCostPaise,
  });

  final String productName;
  final String unit;
  final double qty;
  final int unitPricePaise;
  final int unitCostPaise;

  int get totalPaise => (qty * unitPricePaise).round();

  int get costPaise => (qty * unitCostPaise).round();

  int get marginPaise => totalPaise - costPaise;
}

/// A sale with its lines, its outlet and when it happened.
class Bill {
  const Bill({
    required this.id,
    required this.outletName,
    required this.soldAt,
    required this.totalPaise,
    required this.lines,
    this.outletId,
    this.paymentMethod,
    this.cancelledAt,
  });

  final String id;
  final String outletName;
  final String? outletId;
  final DateTime soldAt;
  final DateTime? cancelledAt;

  bool get cancelled => cancelledAt != null;

  /// The total stored on the sale row. The receipt prints this, not a fresh
  /// sum, so a reprint can never disagree with what was charged.
  final int totalPaise;

  final List<BillLine> lines;
  final String? paymentMethod;

  /// Units on the bill, as a positive number.
  double get items =>
      lines.fold(0, (double sum, BillLine line) => sum + line.qty);

  /// The lines' own sum, for checking the stored total.
  int get linesTotalPaise =>
      lines.fold(0, (int sum, BillLine line) => sum + line.totalPaise);

  int get costPaise =>
      lines.fold(0, (int sum, BillLine line) => sum + line.costPaise);

  int get marginPaise => totalPaise - costPaise;
}

/// One row of the bill history.
///
/// The list answers "which sale was it" without loading every line: opening a
/// row fetches the lines it needs.
class BillSummary {
  const BillSummary({
    required this.id,
    required this.outletName,
    required this.soldAt,
    required this.totalPaise,
    required this.items,
    this.paymentMethod,
    this.cancelledAt,
  });

  final String id;
  final String outletName;
  final DateTime soldAt;
  final int totalPaise;
  final double items;
  final String? paymentMethod;
  final DateTime? cancelledAt;

  bool get cancelled => cancelledAt != null;
}
