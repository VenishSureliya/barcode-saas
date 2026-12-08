/// What the shelves are worth, and what is not moving.
///
/// The outlet comparison answers "which shop earned more". These answers are
/// about the goods themselves: what the stock cost, what it would bring in,
/// which categories hold the money, and which pile has stopped selling. All of
/// it is derived from the catalogue and the stock levels the app already reads,
/// plus one small last-sale lookup, so no figure here can disagree with the
/// inventory screen.
library;

import 'entities.dart';

/// The name a product without a category is grouped under.
const String uncategorised = 'Uncategorised';

/// Units on hand for each product, business-wide.
///
/// A negative shelf is an oversold outlet, not stock the business owns, so it
/// does not cancel another outlet's stock. This matches `outlet_comparison`,
/// which also clamps each outlet before summing.
Map<String, double> stockByProduct({
  required List<Product> products,
  required List<StockLevel> levels,
}) {
  final Set<String> known = <String>{
    for (final Product product in products) product.id,
  };
  final Map<String, double> stock = <String, double>{
    for (final String id in known) id: 0,
  };

  for (final StockLevel level in levels) {
    if (!known.contains(level.productId) || level.qty <= 0) continue;
    stock[level.productId] = stock[level.productId]! + level.qty;
  }

  return stock;
}

/// What the stock on hand is worth, at cost and at list price.
class StockValue {
  const StockValue({
    required this.qty,
    required this.costPaise,
    required this.listPaise,
  });

  final double qty;
  final int costPaise;
  final int listPaise;

  /// The margin still locked in the goods, if every unit sells at list price.
  int get marginPaise => listPaise - costPaise;

  /// The margin as a share of the list value.
  double get marginRate => listPaise == 0 ? 0 : marginPaise / listPaise;
}

StockValue valueStock({
  required List<Product> products,
  required List<StockLevel> levels,
}) {
  final Map<String, double> stock = stockByProduct(
    products: products,
    levels: levels,
  );
  double qty = 0;
  int cost = 0;
  int list = 0;

  for (final Product product in products) {
    final double onHand = stock[product.id] ?? 0;
    if (onHand <= 0) continue;
    qty += onHand;
    cost += (product.costPaise * onHand).round();
    list += (product.pricePaise * onHand).round();
  }

  return StockValue(qty: qty, costPaise: cost, listPaise: list);
}

/// One category's share of the stock.
class CategoryValue {
  const CategoryValue({
    required this.category,
    required this.qty,
    required this.costPaise,
    required this.listPaise,
  });

  final String category;
  final double qty;
  final int costPaise;
  final int listPaise;

  int get marginPaise => listPaise - costPaise;
}

/// Stock grouped by category, biggest list value first.
///
/// A product without a category is not hidden: it lands in [uncategorised],
/// because an unlabelled pile is exactly what a shopkeeper needs to see.
List<CategoryValue> valueByCategory({
  required List<Product> products,
  required List<StockLevel> levels,
}) {
  final Map<String, double> stock = stockByProduct(
    products: products,
    levels: levels,
  );
  final Map<String, ({double qty, int cost, int list})> totals =
      <String, ({double qty, int cost, int list})>{};

  for (final Product product in products) {
    final double onHand = stock[product.id] ?? 0;
    if (onHand <= 0) continue;
    final String category = _categoryOf(product);
    final ({double qty, int cost, int list}) running =
        totals[category] ?? (qty: 0.0, cost: 0, list: 0);
    totals[category] = (
      qty: running.qty + onHand,
      cost: running.cost + (product.costPaise * onHand).round(),
      list: running.list + (product.pricePaise * onHand).round(),
    );
  }

  final List<CategoryValue> rows = <CategoryValue>[
    for (final MapEntry<String, ({double qty, int cost, int list})> entry
        in totals.entries)
      CategoryValue(
        category: entry.key,
        qty: entry.value.qty,
        costPaise: entry.value.cost,
        listPaise: entry.value.list,
      ),
  ];
  rows.sort((CategoryValue a, CategoryValue b) {
    final int byValue = b.listPaise.compareTo(a.listPaise);
    return byValue != 0 ? byValue : a.category.compareTo(b.category);
  });
  return rows;
}

String _categoryOf(Product product) {
  final String? category = product.category?.trim();
  return category == null || category.isEmpty ? uncategorised : category;
}

/// One outlet's physical flow for a period.
///
/// Four numbers, because a movement is either stock arriving, stock leaving
/// without a sale, a sale, or damage. Transfers and adjustments are folded into
/// arrived/left rather than given columns of their own; the ledger still names
/// each row for anyone who wants the detail.
class OutletMovement {
  const OutletMovement({
    required this.outletId,
    required this.outletName,
    required this.inQty,
    required this.outQty,
    required this.soldQty,
    required this.damagedQty,
  });

  final String outletId;
  final String outletName;
  final double inQty;
  final double outQty;
  final double soldQty;
  final double damagedQty;

  /// Everything that left the shelf, for any reason.
  double get leftQty => outQty + soldQty + damagedQty;

  bool get isEmpty =>
      inQty == 0 && outQty == 0 && soldQty == 0 && damagedQty == 0;
}

/// One product sitting on a shelf without selling.
class DeadStockItem {
  const DeadStockItem({
    required this.product,
    required this.qty,
    required this.costPaise,
    this.lastSoldAt,
  });

  final Product product;
  final double qty;

  /// What the dead units cost the business.
  final int costPaise;

  /// The last recorded sale, or null when the product has never sold.
  final DateTime? lastSoldAt;

  /// Days since the last sale, or null when it has never sold.
  int? daysSinceSold(DateTime now) =>
      lastSoldAt == null ? null : now.difference(lastSoldAt!).inDays;
}

/// Stock that has not sold in [days], most money first.
///
/// A product that has never sold has no sale date to compare, so its age is
/// measured from when it entered the catalogue. That keeps a product received
/// last week out of a report about stock that will not move. Inactive products
/// are left out: they are a catalogue problem, not a stock problem.
List<DeadStockItem> deadStock({
  required List<Product> products,
  required List<StockLevel> levels,
  required Map<String, DateTime> lastSold,
  required int days,
  required DateTime now,
}) {
  final Map<String, double> stock = stockByProduct(
    products: products,
    levels: levels,
  );
  final List<DeadStockItem> items = <DeadStockItem>[];

  for (final Product product in products) {
    if (!product.active) continue;
    final double onHand = stock[product.id] ?? 0;
    if (onHand <= 0) continue;

    final DateTime? soldAt = lastSold[product.id];
    if (soldAt != null) {
      if (now.difference(soldAt).inDays <= days) continue;
    } else {
      final DateTime? createdAt = product.createdAt;
      if (createdAt == null) continue;
      if (now.difference(createdAt).inDays <= days) continue;
    }

    items.add(
      DeadStockItem(
        product: product,
        qty: onHand,
        costPaise: (product.costPaise * onHand).round(),
        lastSoldAt: soldAt,
      ),
    );
  }

  items.sort((DeadStockItem a, DeadStockItem b) {
    final int byValue = b.costPaise.compareTo(a.costPaise);
    return byValue != 0 ? byValue : a.product.name.compareTo(b.product.name);
  });
  return items;
}
