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

/// A bill's printed number, built from its day and the day's sequence:
/// `DDMMYY` followed by at least three digits (`011226001`).
String formatBillNo(DateTime date, int sequence) {
  final String day = date.day.toString().padLeft(2, '0');
  final String month = date.month.toString().padLeft(2, '0');
  final String year = (date.year % 100).toString().padLeft(2, '0');
  final int safeSequence = sequence < 1 ? 1 : sequence;
  return '$day$month$year${safeSequence.toString().padLeft(3, '0')}';
}

/// What a person typed or scanned as a bill number, before matching it.
///
/// Spaces, hyphens and case are noise from reading a slip or pasting a scan;
/// the stored number is upper-case and has neither.
String normaliseBillNoInput(String raw) =>
    raw.trim().toUpperCase().replaceAll(RegExp(r'[\s-]+'), '');

/// What the sale bill barcode encodes: `GSB` followed by the printed number.
String saleScanCode(String billNo) => 'GSB${normaliseBillNoInput(billNo)}';

/// The bill number inside a scanned code, or null when [raw] is not a bill.
///
/// A sale scan starts with `GSB` and carries at least nine digits — the six
/// of the date plus the three-digit daily sequence. Product barcodes are pure
/// digits, so the prefix cannot collide with a shelf item.
String? parseSaleScanToken(String raw) {
  final String normalised = normaliseBillNoInput(raw);
  final RegExpMatch? match = RegExp(r'^GSB(\d{9,})$').firstMatch(normalised);
  return match?.group(1);
}

/// Whether [raw] looks like a scanned bill rather than a product barcode.
bool looksLikeSaleScanToken(String raw) => parseSaleScanToken(raw) != null;

/// How a bill is named on screen: its printed number when it has one, else
/// the short sale id that old receipts and URLs still use.
String billReference(String id, String? billNo) {
  final String normalised = billNo == null ? '' : normaliseBillNoInput(billNo);
  return normalised.isEmpty ? shortSaleId(id) : normalised;
}

/// Where a customer owes money, or a supplier is owed money.
enum BillPaymentStatus {
  paid('Paid'),
  pending('Pending'),
  partiallyPaid('Partially paid'),
  cancelled('Cancelled');

  const BillPaymentStatus(this.label);

  /// The words shown beside a bill, payment or purchase.
  final String label;

  /// Parses the labels the database views produce: `pending`,
  /// `partially_paid`, `paid` and `cancelled`.
  ///
  /// A missing status is read as paid: sales recorded before the ledger
  /// existed were settled at the counter, and treating them as debts would
  /// invent money the customer does not owe.
  static BillPaymentStatus parse(Object? raw) {
    final String value = '${raw ?? ''}'.trim().toLowerCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    return switch (value) {
      'pending' || 'unpaid' || 'due' => BillPaymentStatus.pending,
      'partially_paid' ||
      'partiallypaid' ||
      'partial' ||
      'part_paid' => BillPaymentStatus.partiallyPaid,
      'cancelled' ||
      'canceled' ||
      'void' ||
      'voided' => BillPaymentStatus.cancelled,
      _ => BillPaymentStatus.paid,
    };
  }

  /// The value written to the database.
  String get dbValue => switch (this) {
    BillPaymentStatus.paid => 'paid',
    BillPaymentStatus.pending => 'pending',
    BillPaymentStatus.partiallyPaid => 'partially_paid',
    BillPaymentStatus.cancelled => 'cancelled',
  };
}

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
    this.billNo,
    this.customerName,
    this.paymentStatus = BillPaymentStatus.paid,
    this.outstandingPaise = 0,
  });

  final String id;
  final String outletName;
  final String? outletId;
  final DateTime soldAt;
  final DateTime? cancelledAt;
  final String? paymentMethod;

  /// The printed bill number (`DDMMYY` + daily sequence), when the sale has
  /// one. Older rows read by their short id instead.
  final String? billNo;

  /// The customer's name as printed on the bill; null for a walk-in sale.
  final String? customerName;

  /// Whether the bill was settled, is owed in full, part-paid or cancelled.
  final BillPaymentStatus paymentStatus;

  /// What the customer still owes on this bill, in paise.
  final int outstandingPaise;

  bool get cancelled => cancelledAt != null;

  /// Whether a customer has already paid part or all of a credit bill. A
  /// credit sale cancelled after money changed hands would lose track of that
  /// payment, so the till refuses to cancel it.
  bool get hasRecordedPayment =>
      (paymentMethod ?? '').trim().toLowerCase() == 'credit' && paidPaise > 0;

  String get reference => billReference(id, billNo);

  /// What has been paid against the bill. Cancelled sales have no balance.
  int get paidPaise {
    final int paid = totalPaise - outstandingPaise;
    return paid < 0 ? 0 : paid;
  }

  /// The total stored on the sale row. The receipt prints this, not a fresh
  /// sum, so a reprint can never disagree with what was charged.
  final int totalPaise;

  final List<BillLine> lines;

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
    this.billNo,
    this.customerName,
    this.paymentStatus = BillPaymentStatus.paid,
    this.outstandingPaise = 0,
  });

  final String id;
  final String outletName;
  final DateTime soldAt;
  final int totalPaise;
  final double items;
  final String? paymentMethod;
  final DateTime? cancelledAt;
  final String? billNo;
  final String? customerName;
  final BillPaymentStatus paymentStatus;
  final int outstandingPaise;

  bool get cancelled => cancelledAt != null;

  String get reference => billReference(id, billNo);

  int get paidPaise {
    final int paid = totalPaise - outstandingPaise;
    return paid < 0 ? 0 : paid;
  }
}
