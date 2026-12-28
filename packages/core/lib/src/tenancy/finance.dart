/// Customers, suppliers, purchases and expenses: the rest of the shop's money.
///
/// Every amount is integer paise, matching sales and stock. Views in the
/// database compute the balances; these models only carry them to the screen
/// and expose the labels a person reads.
library;

import 'bills.dart';

/// A customer of the shop, with what they still owe across their bills.
class Customer {
  const Customer({
    required this.id,
    required this.businessId,
    required this.name,
    required this.active,
    this.phone,
    this.outstandingPaise = 0,
    this.openBillCount = 0,
    this.oldestDueAt,
  });

  final String id;
  final String businessId;
  final String name;
  final String? phone;
  final bool active;
  final int outstandingPaise;

  /// How many unsettled bills make up [outstandingPaise].
  final int openBillCount;

  /// When the oldest unsettled bill was sold, when there is one.
  final DateTime? oldestDueAt;

  bool get hasOutstanding => outstandingPaise > 0;

  /// `RM` for "Rohan Mehta", `R` for a single name, `?` for a blank.
  String get initials {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final String first = parts.first.substring(0, 1);
    if (parts.length == 1) return first.toUpperCase();
    return (first + parts[1].substring(0, 1)).toUpperCase();
  }
}

/// One bill on a customer's ledger, as `customer_bills` returns it.
class CustomerBill {
  const CustomerBill({
    required this.saleId,
    required this.billNo,
    required this.soldAt,
    required this.outletName,
    required this.totalPaise,
    required this.paidPaise,
    required this.outstandingPaise,
    this.paymentStatus = BillPaymentStatus.paid,
  });

  final String saleId;
  final String billNo;
  final DateTime soldAt;
  final String outletName;
  final int totalPaise;
  final int paidPaise;
  final int outstandingPaise;
  final BillPaymentStatus paymentStatus;

  String get reference => billReference(saleId, billNo);

  bool get cancelled => paymentStatus == BillPaymentStatus.cancelled;

  bool get settled =>
      paymentStatus == BillPaymentStatus.paid || outstandingPaise <= 0;
}

/// A supplier, with the balance owed across their open purchases.
class SupplierBalance {
  const SupplierBalance({
    required this.id,
    required this.businessId,
    required this.name,
    required this.active,
    required this.outstandingPaise,
    required this.billCount,
    this.phone,
    this.billedPaise = 0,
    this.paidPaise = 0,
    this.oldestOpenAt,
    this.lastBillAt,
  });

  /// The view names this id `supplier_id`; the model keeps the plain `id`.
  final String id;
  final String businessId;
  final String name;
  final String? phone;
  final bool active;

  final int billedPaise;
  final int paidPaise;
  final int outstandingPaise;

  /// Open purchases that still carry a balance.
  final int billCount;
  final DateTime? oldestOpenAt;
  final DateTime? lastBillAt;

  bool get hasOutstanding => outstandingPaise > 0;

  String get initials {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final String first = parts.first.substring(0, 1);
    if (parts.length == 1) return first.toUpperCase();
    return (first + parts[1].substring(0, 1)).toUpperCase();
  }
}

/// The same shape under the shorter name a screen or test may reach for.
typedef Supplier = SupplierBalance;

/// How a stored payment method reads to a person: `Cash`, `UPI`, `Card`,
/// `Bank`, `Other`, and `Udhaar` for a credit sale. Never returns the raw
/// lowercase database token.
String paymentMethodLabel(Object? raw) {
  final String value = '${raw ?? ''}'.trim().toLowerCase();
  return switch (value) {
    'cash' || '' => 'Cash',
    'upi' => 'UPI',
    'card' => 'Card',
    'bank' => 'Bank',
    'other' => 'Other',
    'credit' || 'udhaar' || 'khata' || 'credit_sale' => 'Udhaar',
    _ => _displayTitleCase(value),
  };
}

String _displayTitleCase(String raw) {
  final String text = raw.trim();
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1).toLowerCase();
}

/// A customer's bills newest first, with the sale id breaking ties.
///
/// `customer_bills` reads chronologically so FIFO allocation is easy to see in
/// SQL, while the khata screen reads newest first; the repository applies this
/// order after mapping so the page never depends on the RPC's ordering.
List<CustomerBill> sortCustomerBillsNewestFirst(Iterable<CustomerBill> bills) =>
    bills.toList()..sort((CustomerBill a, CustomerBill b) {
      final int byDate = b.soldAt.compareTo(a.soldAt);
      return byDate != 0 ? byDate : b.saleId.compareTo(a.saleId);
    });

/// One purchase line sent to `record_purchase`.
class PurchaseLineDraft {
  const PurchaseLineDraft({
    required this.productId,
    required this.outletId,
    required this.qty,
    required this.unitCostPaise,
  });

  final String productId;
  final String outletId;
  final double qty;
  final int unitCostPaise;

  int get lineTotalPaise => (qty * unitCostPaise).round();

  Map<String, Object?> toJson() => <String, Object?>{
    'product_id': productId,
    'outlet_id': outletId,
    'qty': qty,
    'unit_cost_paise': unitCostPaise,
  };
}

/// Where a purchase stands: waiting, partly paid, settled or voided.
enum PurchaseStatus {
  pending('Pending'),
  partiallyPaid('Partially paid'),
  paid('Paid'),
  voided('Voided');

  const PurchaseStatus(this.label);

  final String label;

  static PurchaseStatus parse(Object? raw) {
    final String value = '${raw ?? ''}'.trim().toLowerCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    return switch (value) {
      'pending' || 'unpaid' || 'open' || 'due' => PurchaseStatus.pending,
      'partially_paid' ||
      'partly_paid' ||
      'partiallypaid' ||
      'partlypaid' ||
      'partial' ||
      'part_paid' => PurchaseStatus.partiallyPaid,
      'voided' || 'void' || 'cancelled' || 'canceled' => PurchaseStatus.voided,
      'paid' => PurchaseStatus.paid,
      // A status this client does not know must not claim the bill is settled;
      // showing it as pending is the safe side for money still owed.
      _ => PurchaseStatus.pending,
    };
  }

  String get dbValue => switch (this) {
    PurchaseStatus.pending => 'pending',
    PurchaseStatus.partiallyPaid => 'partially_paid',
    PurchaseStatus.paid => 'paid',
    PurchaseStatus.voided => 'voided',
  };
}

/// One row of `purchase_balances`: what a purchase cost and what is still due.
class PurchaseBalance {
  const PurchaseBalance({
    required this.id,
    required this.businessId,
    required this.supplierId,
    required this.supplierName,
    required this.purchasedAt,
    required this.totalPaise,
    required this.paidPaise,
    required this.balancePaise,
    this.invoiceNo,
    this.dueDate,
    this.status = 'pending',
    this.voidedAt,
  });

  /// The view names this id `purchase_id`; the model keeps the plain `id`.
  final String id;
  final String businessId;
  final String supplierId;
  final String supplierName;
  final String? invoiceNo;
  final DateTime purchasedAt;
  final DateTime? dueDate;
  final int totalPaise;
  final int paidPaise;
  final int balancePaise;

  /// The database label, kept raw so an unexpected status is not lost.
  final String status;
  final DateTime? voidedAt;

  PurchaseStatus get paymentStatus => PurchaseStatus.parse(status);

  String get statusLabel => paymentStatus.label;

  bool get isVoided =>
      voidedAt != null || paymentStatus == PurchaseStatus.voided;

  bool get isOpen => !isVoided && balancePaise > 0;

  String get reference => invoiceNo != null && invoiceNo!.trim().isNotEmpty
      ? invoiceNo!.trim()
      : billReference(id, null);

  bool isOverdue(DateTime now) {
    final DateTime? due = dueDate;
    if (!isOpen || due == null) return false;
    // A due date is a calendar day, not an instant: a bill due today is not
    // overdue until tomorrow starts.
    final DateTime localNow = now.toLocal();
    final DateTime today = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
    );
    final DateTime localDue = due.toLocal();
    final DateTime dueDay = DateTime(
      localDue.year,
      localDue.month,
      localDue.day,
    );
    return dueDay.isBefore(today);
  }
}

/// Where an expense sits in the owner's approval queue.
enum ExpenseStatus {
  pending('Pending'),
  approved('Approved'),
  rejected('Rejected'),
  voided('Voided');

  const ExpenseStatus(this.label);

  final String label;

  static ExpenseStatus parse(Object? raw) {
    final String value = '${raw ?? ''}'.trim().toLowerCase().replaceAll(
      RegExp(r'[\s-]+'),
      '_',
    );
    return switch (value) {
      'approved' || 'approve' => ExpenseStatus.approved,
      'rejected' || 'declined' || 'denied' => ExpenseStatus.rejected,
      'voided' || 'void' || 'cancelled' || 'canceled' => ExpenseStatus.voided,
      _ => ExpenseStatus.pending,
    };
  }

  bool get isDecidable => this == ExpenseStatus.pending;

  bool get isVoided => this == ExpenseStatus.voided;

  String get dbValue => switch (this) {
    ExpenseStatus.pending => 'pending',
    ExpenseStatus.approved => 'approved',
    ExpenseStatus.rejected => 'rejected',
    ExpenseStatus.voided => 'voided',
  };
}

/// One shop expense, from the person who paid to the owner's decision.
class Expense {
  const Expense({
    required this.id,
    required this.businessId,
    required this.category,
    required this.amountPaise,
    required this.paidFrom,
    required this.incurredOn,
    required this.createdAt,
    this.outletId,
    this.outletName,
    this.payee = '',
    this.note = '',
    this.status = ExpenseStatus.pending,
    this.createdByName,
    this.decisionNote,
    this.createdBy,
    this.payerUserId,
    this.decidedBy,
    this.decidedAt,
    this.voidedAt,
    this.voidReason,
  });

  final String id;
  final String businessId;
  final String? outletId;
  final String? outletName;
  final String category;
  final String payee;
  final String note;
  final int amountPaise;

  /// The account or pocket the money came from, as the database records it.
  final String paidFrom;
  final ExpenseStatus status;
  final DateTime incurredOn;
  final DateTime createdAt;
  final String? createdByName;
  final String? decisionNote;
  final String? createdBy;
  final String? payerUserId;
  final String? decidedBy;
  final DateTime? decidedAt;
  final DateTime? voidedAt;
  final String? voidReason;

  bool get isPending => status == ExpenseStatus.pending;

  bool get isApproved => status == ExpenseStatus.approved;

  bool get isRejected => status == ExpenseStatus.rejected;

  bool get isVoided => status == ExpenseStatus.voided;

  /// The outlet name when the repository or store supplied one, else null so
  /// the screen can resolve [outletId] from its own cached outlets.
  String? resolvedOutletName(Map<String, String> outletNames) =>
      outletName ?? (outletId == null ? null : outletNames[outletId]);
}

/// The fields an expense form edits.
///
/// Kept beside the model so a form can hold one object while the repository
/// hands the same values to `create_expense`.
class ExpenseDraft {
  const ExpenseDraft({
    required this.amountPaise,
    required this.category,
    required this.paidFrom,
    this.outletId,
    this.payee,
    this.note,
    this.incurredOn,
  });

  final int amountPaise;
  final String category;
  final String paidFrom;
  final String? outletId;
  final String? payee;
  final String? note;
  final DateTime? incurredOn;
}
