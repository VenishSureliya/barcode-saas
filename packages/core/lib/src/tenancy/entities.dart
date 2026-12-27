import 'bills.dart';
import 'product_pricing.dart';
import 'requests.dart';
import 'role.dart';

/// The tenant. A person can belong to several, which is why nothing here holds
/// the signed-in user's role.
class Business {
  const Business({
    required this.id,
    required this.name,
    required this.currency,
    required this.createdAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String currency;
  final DateTime createdAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

/// A shop inside a business. The catalogue and prices belong to the business;
/// stock and sales belong to an outlet.
class Outlet {
  const Outlet({
    required this.id,
    required this.businessId,
    required this.name,
    required this.active,
    this.address,
  });

  final String id;
  final String businessId;
  final String name;
  final String? address;
  final bool active;
}

/// A person's place in a business, joined with the name they use.
class Member {
  const Member({
    required this.membershipId,
    required this.userId,
    required this.fullName,
    required this.role,
    required this.active,
    required this.joinedAt,
  });

  final String membershipId;
  final String userId;
  final String fullName;
  final BusinessRole role;
  final bool active;
  final DateTime joinedAt;

  /// `VS` for "Venish Sureliya", `V` for one name, `?` for a blank.
  String get initials {
    final List<String> parts = fullName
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

/// The business-wide catalogue. One price applies at every outlet.
class Product {
  const Product({
    required this.id,
    required this.businessId,
    required this.name,
    required this.unit,
    required this.costPaise,
    required this.pricePaise,
    required this.reorderPoint,
    required this.active,
    this.barcode,
    this.category,
    this.createdAt,
    this.pricing,
  });

  final String id;
  final String businessId;
  final String? barcode;
  final String name;
  final String? category;
  final String unit;
  final int costPaise;
  final int pricePaise;
  final double reorderPoint;
  final bool active;
  final DateTime? createdAt;

  /// The stored pricing configuration; null only for rows created before the
  /// catalogue had one. Read it through [pricingConfig].
  final PricingConfig? pricing;

  /// The effective configuration. Legacy products are migrated conceptually to
  /// MRP = selling price, 0 % margin and 0 % GST, which reproduces their price.
  PricingConfig get pricingConfig =>
      pricing ?? PricingConfig.legacy(pricePaise: pricePaise);
}

/// Stock on hand for one product at one outlet. Derived from the ledger.
class StockLevel {
  const StockLevel({
    required this.productId,
    required this.outletId,
    required this.qty,
  });

  final String productId;
  final String outletId;
  final double qty;
}

/// One line in the stock ledger for a product.
///
/// The screen never edits a number on hand; it appends a movement and reads
/// the sum back. Showing those lines is what makes the count trustworthy.
class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.outletId,
    required this.kind,
    required this.qty,
    required this.createdAt,
    this.note,
  });

  final String id;
  final String productId;
  final String outletId;
  final String kind;
  final double qty;
  final DateTime createdAt;
  final String? note;
}

/// The headline totals for a period.
class BusinessSummary {
  const BusinessSummary({
    required this.revenuePaise,
    required this.cogsPaise,
    required this.saleCount,
    required this.itemsSold,
    required this.stockValuePaise,
    required this.lowStockCount,
    required this.outletCount,
    required this.productCount,
  });

  final int revenuePaise;
  final int cogsPaise;
  final int saleCount;
  final double itemsSold;
  final int stockValuePaise;
  final int lowStockCount;
  final int outletCount;
  final int productCount;

  int get profitPaise => revenuePaise - cogsPaise;
}

/// The same totals for the signed-in person, so an employee can see their own
/// day without reading a colleague's rows.
class PersonSummary {
  const PersonSummary({
    required this.revenuePaise,
    required this.cogsPaise,
    required this.saleCount,
    required this.itemsSold,
  });

  final int revenuePaise;
  final int cogsPaise;
  final int saleCount;
  final double itemsSold;

  int get profitPaise => revenuePaise - cogsPaise;
}

/// One point in a revenue series: a bucket start, the money taken in it and
/// how many receipts made it up.
class SalesPoint {
  const SalesPoint({
    required this.at,
    required this.revenuePaise,
    this.saleCount = 0,
  });

  final DateTime at;
  final int revenuePaise;
  final int saleCount;
}

/// What kind of event a sale-activity row records.
enum SaleActivityKind { sale, cancellation }

/// One line of the dashboard's sales activity: a sale recorded, or that sale
/// cancelled later. [at] is when this event happened, so a cancellation sorts
/// at the moment it was made rather than at the original sale time.
class SaleActivity {
  const SaleActivity({
    required this.saleId,
    required this.at,
    required this.actorName,
    required this.outletName,
    required this.totalPaise,
    required this.items,
    required this.productNames,
    this.kind = SaleActivityKind.sale,
    this.sellerName,
    this.billNo,
    this.customerName,
    this.paymentStatus = BillPaymentStatus.paid,
    this.outstandingPaise = 0,
  });

  final String saleId;
  final DateTime at;
  final String actorName;
  final String outletName;
  final int totalPaise;
  final double items;
  final List<String> productNames;
  final SaleActivityKind kind;
  final String? billNo;
  final String? customerName;
  final BillPaymentStatus paymentStatus;
  final int outstandingPaise;

  /// Who rang up the original sale, when that differs from the actor of this
  /// event (for example an owner cancelling an employee's sale).
  final String? sellerName;

  bool get cancelled => kind == SaleActivityKind.cancellation;

  String get reference => billReference(saleId, billNo);

  bool get isSettled => paymentStatus == BillPaymentStatus.paid;

  /// The product names in a short sentence for the row, e.g. "Solstice Desk
  /// Lamp and 1 more".
  String get productSummary {
    if (productNames.isEmpty) return 'items';
    if (productNames.length == 1) return productNames.first;
    return '${productNames.first} +${productNames.length - 1} more';
  }
}

/// One product a shop sold, used for the "top five" list.
class SoldItem {
  const SoldItem({
    required this.productId,
    required this.name,
    required this.qty,
    required this.revenuePaise,
  });

  final String productId;
  final String name;
  final double qty;
  final int revenuePaise;
}

/// One row of the outlet comparison.
class OutletSnapshot {
  const OutletSnapshot({
    required this.outletId,
    required this.name,
    required this.revenuePaise,
    required this.saleCount,
    required this.itemsSold,
    required this.cogsPaise,
    required this.stockValuePaise,
    required this.lowStockCount,
    this.topItems = const <SoldItem>[],
  });

  final String outletId;
  final String name;
  final int revenuePaise;
  final int saleCount;
  final double itemsSold;
  final int cogsPaise;
  final int stockValuePaise;
  final int lowStockCount;
  final List<SoldItem> topItems;

  int get grossMarginPaise => revenuePaise - cogsPaise;
}

/// A decision or an economic event, with the person who caused it.
class ActivityEvent {
  const ActivityEvent({
    required this.occurredAt,
    required this.actorName,
    required this.action,
    this.detail = const <String, Object?>{},
  });

  final DateTime occurredAt;
  final String actorName;
  final String action;
  final Map<String, Object?> detail;
}

/// A redeemed key waiting for an owner.
class JoinRequest {
  const JoinRequest({
    required this.id,
    required this.businessId,
    required this.userId,
    required this.memberName,
    required this.role,
    required this.status,
    required this.requestedAt,
    this.businessName = '',
    this.note,
  });

  final String id;
  final String businessId;

  /// Known when the person reads their own requests, before they are a member.
  final String businessName;
  final String userId;
  final String memberName;
  final BusinessRole role;
  final RequestStatus status;
  final DateTime requestedAt;
  final String? note;
}

/// An employee's proposed catalogue change.
class ChangeRequest {
  const ChangeRequest({
    required this.id,
    required this.businessId,
    required this.kind,
    required this.payload,
    required this.requestedBy,
    required this.status,
    required this.requestedAt,
    this.productId,
    this.requesterName,
    this.note,
  });

  final String id;
  final String businessId;
  final String? productId;
  final ChangeKind kind;
  final Map<String, Object?> payload;
  final String requestedBy;
  final String? requesterName;
  final RequestStatus status;
  final DateTime requestedAt;
  final String? note;
}

/// An owner asking the developer to let them leave.
class LeaveRequest {
  const LeaveRequest({
    required this.id,
    required this.businessId,
    required this.businessName,
    required this.userId,
    required this.memberName,
    required this.status,
    required this.requestedAt,
  });

  final String id;
  final String businessId;
  final String businessName;
  final String userId;
  final String memberName;
  final RequestStatus status;
  final DateTime requestedAt;
}

/// One row of the developer's business directory.
class BusinessDirectoryEntry {
  const BusinessDirectoryEntry({
    required this.businessId,
    required this.name,
    required this.createdAt,
    required this.outletCount,
    required this.ownerCount,
    required this.employeeCount,
    required this.ownerNames,
    required this.outletNames,
    this.deletedAt,
    this.lastSaleAt,
  });

  final String businessId;
  final String name;
  final DateTime createdAt;
  final DateTime? deletedAt;
  final int outletCount;
  final int ownerCount;
  final int employeeCount;
  final String ownerNames;
  final String outletNames;
  final DateTime? lastSaleAt;

  bool get isDeleted => deletedAt != null;
}
