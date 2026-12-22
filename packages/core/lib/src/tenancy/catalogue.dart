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
/// A blank query matches everything.
bool productMatchesQuery(Product product, String query) {
  final String needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return product.name.toLowerCase().contains(needle) ||
      (product.barcode?.toLowerCase().contains(needle) ?? false);
}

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
