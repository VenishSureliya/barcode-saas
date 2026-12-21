/// Changing a price is an economic event, so it is planned on the device and
/// applied once.
///
/// The preview and the transaction use the same arithmetic, [roundToStep], so
/// the number an owner approves is the number the database writes. The plan
/// only contains products whose price actually moves; a no-op is counted, not
/// written, so the ledger does not fill with rows that say nothing.
library;

import 'entities.dart';
import 'product_pricing.dart';

/// Rounds a value to the nearest [step], never below one step.
///
/// Prices are quoted in rupees with paise, and a shopkeeper thinks in whole
/// rupees. A step of 5000 paise keeps prices on ₹50, which is what a shelf
/// label looks like. The floor matters: a 90 % discount must not make a product
/// free by accident.
int roundToStep(int paise, int step) {
  if (step <= 1) return paise < 1 ? 1 : paise;
  final int rounded = (paise / step).round() * step;
  return rounded < step ? step : rounded;
}

/// One product's proposed price.
class PricePlanLine {
  const PricePlanLine({
    required this.product,
    required this.oldPricePaise,
    required this.newPricePaise,
  });

  final Product product;
  final int oldPricePaise;
  final int newPricePaise;

  int get deltaPaise => newPricePaise - oldPricePaise;

  int? get percentChange => oldPricePaise == 0
      ? null
      : ((newPricePaise - oldPricePaise) * 100 / oldPricePaise).round();
}

/// The result of asking "what if every price moved by this much".
class PricePlan {
  const PricePlan({required this.lines, required this.skipped});

  /// Products whose price changes, in name order.
  final List<PricePlanLine> lines;

  /// Active products in scope whose price would not move.
  final int skipped;

  bool get isEmpty => lines.isEmpty;

  int get changed => lines.length;

  /// The list value of the goods after the change, at today's stock.
  int listValueAfter(Map<String, double> stock) => lines.fold(
    0,
    (int sum, PricePlanLine line) =>
        sum + (line.newPricePaise * (stock[line.product.id] ?? 0)).round(),
  );
}

/// Plans a percentage change to the list price.
///
/// Inactive products are not in the plan: their price is a catalogue detail,
/// not something a shelf will charge. A [category] narrows the plan to one
/// group, and an empty or blank category means every product.
PricePlan planPriceChange({
  required List<Product> products,
  required int percent,
  int roundToPaise = 100,
  String? category,
}) {
  final List<Product> active =
      products
          .where((Product product) => product.active)
          .where(
            (Product product) =>
                category == null ||
                category.isEmpty ||
                product.category == category,
          )
          .toList()
        ..sort((Product a, Product b) => a.name.compareTo(b.name));

  final List<PricePlanLine> lines = <PricePlanLine>[];
  int skipped = 0;

  for (final Product product in active) {
    final PricingConfig oldConfig = product.pricingConfig;
    final int stagedMrp = (oldConfig.mrpPaise * (100 + percent) / 100).round();
    final int nextMrp = roundToStep(stagedMrp, roundToPaise);
    final PricingConfig nextConfig = oldConfig.method == PricingMethod.margin
        ? PricingConfig.margin(
            mrpPaise: nextMrp,
            gstPercentage: oldConfig.gstPercentage,
            marginPercentage: oldConfig.marginPercentage ?? 0,
          )
        : PricingConfig.discount(
            mrpPaise: nextMrp,
            gstPercentage: oldConfig.gstPercentage,
            sellingDiscountPercentage: oldConfig.sellingDiscountPercentage ?? 0,
            purchasingDiscountPercentage:
                oldConfig.purchasingDiscountPercentage ?? 0,
          );
    final ProductPrices prices = calculateProductPrices(
      pricing: nextConfig,
      manualPurchaseCostPaise: product.costPaise,
    );
    if (prices.sellingPricePaise == product.pricePaise &&
        prices.purchasingPricePaise == product.costPaise) {
      skipped++;
      continue;
    }
    lines.add(
      PricePlanLine(
        product: product,
        oldPricePaise: product.pricePaise,
        newPricePaise: prices.sellingPricePaise,
      ),
    );
  }

  return PricePlan(
    lines: List<PricePlanLine>.unmodifiable(lines),
    skipped: skipped,
  );
}

/// One calendar day of price changes, newest first inside the day.
class PriceChangeDay {
  const PriceChangeDay({required this.day, required this.changes});

  final DateTime day;
  final List<PriceChange> changes;

  int get priceMoves =>
      changes.where((PriceChange change) => change.priceChanged).length;

  bool get hasCostMoves =>
      changes.any((PriceChange change) => change.costChanged);
}

/// Splits a newest-first history into days without re-sorting it.
///
/// The query already ordered the rows; grouping only adds headings, exactly as
/// the stock ledger does for its own rows.
List<PriceChangeDay> groupPriceChangesByDay(Iterable<PriceChange> changes) {
  final Map<DateTime, List<PriceChange>> byDay =
      <DateTime, List<PriceChange>>{};
  final List<DateTime> order = <DateTime>[];

  for (final PriceChange change in changes) {
    final DateTime day = DateTime(
      change.changedAt.year,
      change.changedAt.month,
      change.changedAt.day,
    );
    final List<PriceChange>? existing = byDay[day];
    if (existing == null) {
      byDay[day] = <PriceChange>[change];
      order.add(day);
    } else {
      existing.add(change);
    }
  }

  return <PriceChangeDay>[
    for (final DateTime day in order)
      PriceChangeDay(day: day, changes: byDay[day]!),
  ];
}

/// One recorded change to a product's price, as it was and as it is.
class PriceChange {
  const PriceChange({
    required this.id,
    required this.productName,
    required this.oldPricePaise,
    required this.newPricePaise,
    required this.oldCostPaise,
    required this.newCostPaise,
    required this.changedAt,
    this.actorName,
  });

  final String id;
  final String productName;
  final int oldPricePaise;
  final int newPricePaise;
  final int oldCostPaise;
  final int newCostPaise;
  final DateTime changedAt;

  /// Null when the reader may not see who did it, exactly as the stock ledger
  /// hides a colleague's name from someone who is not an owner.
  final String? actorName;

  bool get priceChanged => oldPricePaise != newPricePaise;
  bool get costChanged => oldCostPaise != newCostPaise;

  int get priceDeltaPaise => newPricePaise - oldPricePaise;

  /// The move as a share of the old price, or null when the old price was 0.
  int? get pricePercent => oldPricePaise == 0
      ? null
      : ((newPricePaise - oldPricePaise) * 100 / oldPricePaise).round();
}
