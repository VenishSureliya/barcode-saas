/// The codes a shop makes for itself.
///
/// Most packets arrive with a supplier's barcode. Some do not - a loose item,
/// a bag of rice, a shop's own pack - and the till needs a code all the same,
/// because scanning is the fastest way to bill it. A generated code is an
/// ordinary EAN-13 whose first two digits are 20-29: the range GS1 reserves for
/// a shop's internal use, so it can never collide with a manufacturer's.
library;

/// Appends the EAN-13 check digit to a twelve-digit body.
///
/// The check digit is what lets a scanner reject a smudged label instead of
/// billing the wrong item, so a generated code gets one too.
String ean13(String body) {
  assert(
    RegExp(r'^\d{12}$').hasMatch(body),
    'an EAN-13 body is exactly twelve digits, got "$body"',
  );

  int sum = 0;
  for (int index = 0; index < body.length; index++) {
    final int digit = int.parse(body[index]);
    // Positions count from one: odd weight 1, even weight 3.
    sum += index.isEven ? digit : digit * 3;
  }

  return '$body${(10 - sum % 10) % 10}';
}

/// A fresh code in the store's own range.
///
/// [seed] makes the result repeatable, which is what a test wants; the form
/// lets it default to the clock. [taken] holds the barcodes already in the
/// catalogue: on a clash the counter simply moves to the next body.
String generateBarcode({int? seed, Set<String> taken = const <String>{}}) {
  final int start = seed ?? DateTime.now().microsecondsSinceEpoch;
  // Ten digits after the "20": enough room that a shop will never exhaust it.
  final int body = start.abs() % 10000000000;

  for (int step = 0; step < 10000000000; step++) {
    final String code = ean13(
      '20${(body + step).remainder(10000000000).toString().padLeft(10, '0')}',
    );
    if (!taken.contains(code)) return code;
  }

  // Ten billion candidates is more than a catalogue can hold; this is the
  // compiler's guard rail, not a case a person can reach.
  throw StateError('No free barcode left in the store range.');
}
