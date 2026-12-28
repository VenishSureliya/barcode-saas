import 'package:shadcn_ui/shadcn_ui.dart';

/// The plain words a shop uses for the money screens.
///
/// Everything here turns between what a person reads or types and what the
/// database stores: rupees typed with a decimal point become integer paise, a
/// `paid_from` code becomes a readable label, and a date is printed the way a
/// shopkeeper says it. Keeping the mapping in one place stops two dialogs from
/// disagreeing about whether "UPI" is stored as `UPI` or `upi`.

/// The category choices the expense form offers, in the order they are shown.
const List<String> expenseCategories = <String>[
  'Refreshments',
  'Rent',
  'Utilities',
  'Transport',
  'Shop supplies',
  'Repairs',
  'Other',
];

/// How a customer paid at the counter, or how a supplier was paid.
const List<({String value, String label})> paymentMethods =
    <({String value, String label})>[
      (value: 'cash', label: 'Cash'),
      (value: 'upi', label: 'UPI'),
      (value: 'card', label: 'Card'),
    ];

/// Where a shop expense's money came from.
const List<({String value, String label})> paidFromOptions =
    <({String value, String label})>[
      (value: 'cash', label: 'Cash'),
      (value: 'upi', label: 'UPI'),
      (value: 'card', label: 'Card'),
      (value: 'bank', label: 'Bank'),
      (value: 'personal', label: 'Personal'),
    ];

/// `Cash`, `UPI`, `Card` for a stored payment method.
String paymentMethodLabel(String raw) {
  final String value = raw.trim().toLowerCase();
  for (final ({String value, String label}) option in paymentMethods) {
    if (option.value == value) return option.label;
  }
  return raw.trim().isEmpty ? 'Cash' : _titleCase(raw);
}

/// `Cash`, `UPI`, `Bank` or `Personal` for a stored `paid_from` value.
String paidFromLabel(String raw) {
  final String value = raw.trim().toLowerCase();
  for (final ({String value, String label}) option in paidFromOptions) {
    if (option.value == value) return option.label;
  }
  return raw.trim().isEmpty ? 'Cash' : _titleCase(raw);
}

String _titleCase(String raw) {
  final String text = raw.trim();
  if (text.isEmpty) return text;
  if (text.toLowerCase() == 'upi') return 'UPI';
  return text[0].toUpperCase() + text.substring(1).toLowerCase();
}

/// `₹`-free input text for an integer paise amount: `750` for 75000,
/// `750.50` for 75050. Dialogs prefill this so the person can edit it.
String paiseToInput(int paise) {
  final int absolute = paise.abs();
  final int rupees = absolute ~/ 100;
  final int fraction = absolute % 100;
  final String body = fraction == 0
      ? '$rupees'
      : '$rupees.${fraction.toString().padLeft(2, '0')}';
  return paise < 0 ? '-$body' : body;
}

/// Reads an amount typed in rupees as integer paise.
///
/// Accepts `250`, `250.5` and `250.50`. Anything else - blank, a minus sign,
/// letters, more than two decimal places - returns null so the caller can show
/// a sentence under the field instead of guessing.
int? parseRupeeInput(String raw) {
  final String text = raw.trim();
  if (text.isEmpty) return null;
  final RegExpMatch? match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$')
      .firstMatch(text);
  if (match == null) return null;
  final int? rupees = int.tryParse(match.group(1)!);
  if (rupees == null) return null;
  final int paise = int.parse((match.group(2) ?? '').padRight(2, '0'));
  return rupees * 100 + paise;
}

/// `25 Nov 2026`, the date form every finance row uses.
String formatShopDate(DateTime date) => DateFormat('d MMM yyyy').format(date);
