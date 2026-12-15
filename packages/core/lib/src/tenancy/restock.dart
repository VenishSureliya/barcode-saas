/// Turning "these are low" into "order this much".
///
/// The dashboard already showed which products had fallen to their reorder
/// point. What it could not say was how much to buy, or what the order would
/// cost. This is that arithmetic, kept out of the widget so a purchase list can
/// be checked in a test and reused by a future supplier export.
library;

import '../format/money.dart';
import 'entities.dart';
import 'invariants.dart';

/// How much to order for one product that has fallen to its line.
///
/// The suggestion is the shortfall back to the reorder point, never less than
/// one unit: a product sitting exactly on the line still needs something
/// ordered, otherwise it would stay on the list forever. A product that is not
/// low, or has no reorder point, needs nothing.
double suggestedOrderQty({
  required double onHand,
  required double reorderPoint,
}) {
  if (!isLowStock(onHand: onHand, reorderPoint: reorderPoint)) return 0;
  final double shortfall = reorderPoint - onHand;
  return shortfall < 1 ? 1 : shortfall;
}

/// One product on the purchase list.
class RestockLine {
  const RestockLine({
    required this.product,
    required this.onHand,
    required this.orderQty,
  });

  final Product product;

  /// Total across every outlet, because a purchase is made for the business.
  final double onHand;

  /// Editable: the suggestion is a starting point, not a rule.
  final double orderQty;

  RestockLine withOrder(double qty) =>
      RestockLine(product: product, onHand: onHand, orderQty: qty);

  /// What this line adds to the order, at the cost the product is bought at.
  int get costPaise =>
      orderQty <= 0 ? 0 : (orderQty * product.costPaise).round();
}

/// A purchase list, and what it adds up to.
class RestockPlan {
  const RestockPlan(this.lines);

  final List<RestockLine> lines;

  RestockLine? lineFor(String productId) {
    for (final RestockLine line in lines) {
      if (line.product.id == productId) return line;
    }
    return null;
  }

  /// Products still being ordered. A line edited to zero stays on screen so it
  /// can be brought back, but it does not count.
  int get items => lines.where((RestockLine line) => line.orderQty > 0).length;

  double get units => lines
      .where((RestockLine line) => line.orderQty > 0)
      .fold(0, (double sum, RestockLine line) => sum + line.orderQty);

  int get costPaise =>
      lines.fold(0, (int sum, RestockLine line) => sum + line.costPaise);

  /// A copy of the plan with one line's quantity changed. Every other line is
  /// left exactly as it was, so an edit cannot reorder the list under the
  /// reader's finger.
  RestockPlan withOrder(String productId, double qty) =>
      RestockPlan(<RestockLine>[
        for (final RestockLine line in lines)
          line.product.id == productId ? line.withOrder(qty) : line,
      ]);

  /// The list as plain text, for a supplier message or a note.
  String asText() {
    if (items == 0) return 'Nothing to order.';
    final List<RestockLine> ordered = lines
        .where((RestockLine line) => line.orderQty > 0)
        .toList();
    final String header =
        '$items ${items == 1 ? 'item' : 'items'} · '
        '${formatQty(units)} units · ${formatPaise(costPaise)} at cost';
    return <String>[
      header,
      for (final RestockLine line in ordered)
        '${line.product.name} — ${formatQty(line.orderQty)} '
            '${line.product.unit} (${formatQty(line.onHand)} on hand, '
            'reorder at ${formatQty(line.product.reorderPoint)})',
    ].join('\n');
  }
}

/// Builds the purchase list from the catalogue and the stock totals.
///
/// Worst first: the product with the least cover is the one that runs out
/// first, and a tie is broken by name so two reads of the same data produce the
/// same order. Inactive products are history and are never ordered.
RestockPlan planRestock({
  required List<Product> products,
  required Map<String, double> onHand,
}) {
  final List<RestockLine> lines =
      <RestockLine>[
        for (final Product product in products)
          if (product.active &&
              isLowStock(
                onHand: onHand[product.id] ?? 0,
                reorderPoint: product.reorderPoint,
              ))
            RestockLine(
              product: product,
              onHand: onHand[product.id] ?? 0,
              orderQty: suggestedOrderQty(
                onHand: onHand[product.id] ?? 0,
                reorderPoint: product.reorderPoint,
              ),
            ),
      ]..sort((RestockLine a, RestockLine b) {
        final int byCover = a.onHand.compareTo(b.onHand);
        return byCover != 0
            ? byCover
            : a.product.name.compareTo(b.product.name);
      });

  return RestockPlan(lines);
}
