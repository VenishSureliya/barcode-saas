/// The words a catalogue already uses for its categories and units.
///
/// A shopkeeper should not have to retype "Dairy" or "kg" for the hundredth
/// product. The form offers what the catalogue holds, plus a short list of
/// everyday units so the first product can be added without inventing one.
library;

import 'entities.dart';

/// Units a general shop in India actually bills in. Deliberately short: a long
/// menu makes the right line harder to find than typing it.
const List<String> commonUnits = <String>[
  'pc',
  'kg',
  'g',
  'l',
  'ml',
  'm',
  'box',
  'pack',
  'dozen',
  'pair',
];

/// Every unit the catalogue uses, plus [commonUnits], in one sorted list.
///
/// Case is ignored when deciding whether two spellings are the same unit, and
/// the catalogue's own spelling wins, because that is what its stock lines and
/// prices already say.
List<String> unitChoices(Iterable<Product> products) => _merge(<String>[
  for (final Product product in products) product.unit,
  ...commonUnits,
]);

/// Every category the catalogue uses, sorted, ignoring case when comparing.
///
/// There is no category table: a category is the word on the products. That
/// keeps a shop from having to maintain a second list, and means a category
/// disappears when the last product leaves it.
List<String> categoryChoices(Iterable<Product> products) => _merge(<String>[
  for (final Product product in products)
    if (product.category case final String category) category,
]);

/// True when [product] matches a free-text [query] on its name or barcode.
///
/// The till, Inventory and the home-page search all use this one rule so a
/// product a shopkeeper can find in one place is never hidden in another.
///
/// Matching is word-based and order-independent: a query is split into
/// lowercase letters and digits, punctuation becomes a separator, and every
/// query word must start a word in the product's name (or the whole query can
/// be a barcode). So `pvc pipe 1 inch` finds `PVC Pipe – 1 inch – 6 m`, and
/// `dettol 500` finds `Dettol Antiseptic 500 ml`, while `dettol 250` does not.
/// A blank or punctuation-only query matches every product, as before.
bool productMatchesQuery(Product product, String query) {
  final String compact = _compact(query);
  final List<String> wanted = _tokens(query);
  if (wanted.isEmpty) return true;
  return _matchesTokens(product, wanted, compact);
}

/// How strongly [product] matches [query]: higher is better, and 0 means no
/// match. A blank query scores 1 so every product still qualifies.
///
/// The bands keep the seller's most certain find first:
///
/// - 100 exact barcode
/// - 90 exact name, ignoring case and punctuation
/// - 80 barcode prefix
/// - 70 name starts with the query words in order (`pvc pipe 1`)
/// - 60 name starts with the first query word (`dettol 500` in
///   `Dettol Antiseptic 500 ml`)
/// - 40 every query word appears somewhere in the name
///
/// Sort equal scores by name so the order is stable.
int productSearchScore(Product product, String query) {
  final List<String> wanted = _tokens(query);
  if (wanted.isEmpty) return 1;
  final String compact = _compact(query);
  if (!_matchesTokens(product, wanted, compact)) return 0;

  final String barcode = _compact(product.barcode ?? '');
  if (compact.isNotEmpty && barcode == compact) return 100;

  final List<String> nameTokens = _tokens(product.name);
  if (nameTokens.join(' ') == wanted.join(' ')) return 90;

  if (_isBarcodeQuery(compact) && barcode.startsWith(compact)) return 80;

  if (nameTokens.isNotEmpty && nameTokens.first.startsWith(wanted.first)) {
    return _startsWithPhrase(nameTokens, wanted) ? 70 : 60;
  }
  return 40;
}

bool _matchesTokens(Product product, List<String> wanted, String compact) {
  final String barcode = _compact(product.barcode ?? '');
  if (compact.isNotEmpty && barcode == compact) return true;

  final List<String> nameTokens = _tokens(product.name);
  final bool barcodeLookup = _isBarcodeQuery(compact);
  for (final String token in wanted) {
    final bool inName = nameTokens.any((String word) => word.startsWith(token));
    final bool inBarcode = barcodeLookup && barcode.contains(token);
    if (!inName && !inBarcode) return false;
  }
  return true;
}

/// A barcode lookup is digits only and long enough not to match half the
/// catalogue by accident. Exact barcodes of any spelling still match above.
bool _isBarcodeQuery(String compact) =>
    compact.length >= 3 && RegExp(r'^[0-9]+$').hasMatch(compact);

bool _startsWithPhrase(List<String> nameTokens, List<String> wanted) {
  if (wanted.length > nameTokens.length) return false;
  for (int i = 0; i < wanted.length; i++) {
    if (!nameTokens[i].startsWith(wanted[i])) return false;
  }
  return true;
}

List<String> _tokens(String value) => value
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((String token) => token.isNotEmpty)
    .toList(growable: false);

String _compact(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

List<String> _merge(Iterable<String> words) {
  final Map<String, String> byLower = <String, String>{};
  for (final String word in words) {
    final String trimmed = word.trim();
    if (trimmed.isEmpty) continue;
    byLower.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
  }

  final List<String> sorted = byLower.values.toList()
    ..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return List<String>.unmodifiable(sorted);
}
