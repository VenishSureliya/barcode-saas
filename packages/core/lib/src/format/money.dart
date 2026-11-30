/// Money is integer paise everywhere in the app, exactly as it is in Postgres.
///
/// Formatting happens here, at the edge, and never in the database. Grouping is
/// Indian (`12,34,567`), because that is how the people using this read a number.
library;

/// `₹1,23,456` for 12345600 paise. Paise are dropped only when they are zero,
/// so a price that ends in 50 still shows them.
String formatPaise(int paise) {
  final bool negative = paise < 0;
  final int absolute = paise.abs();
  final int rupees = absolute ~/ 100;
  final int fraction = absolute % 100;
  final String body = '${negative ? '-' : ''}₹${_groupIndian(rupees)}';
  if (fraction == 0) return body;
  return '$body.${fraction.toString().padLeft(2, '0')}';
}

/// Short form for a headline: `₹1.11Cr`, `₹4.9L`, `₹12k`.
String compactPaise(int paise) {
  final bool negative = paise < 0;
  final double rupees = paise.abs() / 100;
  final String sign = negative ? '-' : '';
  if (rupees >= 10000000) {
    return '$sign₹${(rupees / 10000000).toStringAsFixed(2)}Cr';
  }
  if (rupees >= 100000) {
    return '$sign₹${(rupees / 100000).toStringAsFixed(1)}L';
  }
  if (rupees >= 1000) {
    return '$sign₹${(rupees / 1000).toStringAsFixed(0)}k';
  }
  return formatPaise(paise);
}

/// A quantity without a trailing `.0`: 3 not 3.0, 2.5 stays 2.5.
String formatQty(double qty) {
  if (qty == qty.roundToDouble()) return qty.toStringAsFixed(0);
  return qty.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

String _groupIndian(int value) {
  final String digits = value.toString();
  if (digits.length <= 3) return digits;

  final String lastThree = digits.substring(digits.length - 3);
  final List<String> rest = <String>[];
  String head = digits.substring(0, digits.length - 3);
  while (head.length > 2) {
    rest.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) rest.insert(0, head);
  return '${rest.join(',')},$lastThree';
}
