/// Which products earn a label, and how many sheets that is.
///
/// A label is a physical object: printing one for a catalogue entry that has
/// never been on a shelf wastes the sheet it sits on. So a product is included
/// only when it is active, has a barcode that Code 128 can draw, and has had at
/// least one stock movement at the outlet in view. Everything excluded is
/// counted, because "24 labels" is not a useful answer when the reason twelve
/// products are missing is a setting.
library;

import 'entities.dart';

/// An Avery-style A4 sheet: 3 columns by 8 rows.
const int labelColumns = 3;
const int labelRows = 8;
const int labelsPerSheet = labelColumns * labelRows;

/// Whether Code 128 can draw this barcode.
///
/// The printable ASCII range covers what a supplier prints on a box and what a
/// Code 128 B encoder accepts without an escape sequence. A barcode holding a
/// currency sign or an emoji is a typo, not a code. The standard tops out at
/// 80 characters, so anything longer is refused before an encoder throws.
bool canPrintBarcode(String? data) {
  if (data == null) return false;
  final String code = data.trim();
  if (code.isEmpty || code.length > 80) return false;
  for (final int unit in code.codeUnits) {
    if (unit < 0x20 || unit > 0x7E) return false;
  }
  return true;
}

/// The products that will be printed, plus why the rest were left out.
class LabelPlan {
  const LabelPlan({
    required this.products,
    required this.inactive,
    required this.notStocked,
    required this.noBarcode,
  });

  /// The products to print, in name order, one label each.
  final List<Product> products;

  final int inactive;
  final int notStocked;
  final int noBarcode;

  int get count => products.length;

  /// Whole A4 sheets. An empty plan needs none.
  int get sheets =>
      count == 0 ? 0 : (count + labelsPerSheet - 1) ~/ labelsPerSheet;

  /// The labels on the last sheet, so the preview can say what is empty.
  int get onLastSheet => count == 0 ? 0 : count - (sheets - 1) * labelsPerSheet;

  /// The plan split into sheets, each at most [labelsPerSheet] products.
  List<List<Product>> get pages {
    final List<List<Product>> pages = <List<Product>>[];
    for (int start = 0; start < count; start += labelsPerSheet) {
      pages.add(
        products.sublist(
          start,
          start + labelsPerSheet > count ? count : start + labelsPerSheet,
        ),
      );
    }
    return pages;
  }

  bool get isEmpty => products.isEmpty;
}

/// Picks the products for a label sheet.
///
/// [stockedProductIds] is the evidence that a product has moved at the chosen
/// outlet, not that it has stock today. A sold-out product still gets a label;
/// one that was never received does not.
LabelPlan planLabels({
  required List<Product> products,
  required Set<String> stockedProductIds,
  String? category,
}) {
  final List<Product> selected = <Product>[];
  int inactive = 0;
  int notStocked = 0;
  int noBarcode = 0;

  for (final Product product in products) {
    if (category != null && product.category != category) continue;
    if (!product.active) {
      inactive++;
      continue;
    }
    if (!canPrintBarcode(product.barcode)) {
      noBarcode++;
      continue;
    }
    if (!stockedProductIds.contains(product.id)) {
      notStocked++;
      continue;
    }
    selected.add(product);
  }

  selected.sort(
    (Product a, Product b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()),
  );

  return LabelPlan(
    products: List<Product>.unmodifiable(selected),
    inactive: inactive,
    notStocked: notStocked,
    noBarcode: noBarcode,
  );
}
