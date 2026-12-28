import 'dart:math';

/// A fresh UUID v4 for an idempotent money write.
///
/// The database stores `client_request_id` on sales, customer payments,
/// purchases, supplier payments and expenses and returns the existing row when
/// the same id is sent again. Callers generate one key per submission, reuse it
/// while retrying the same fields, and clear it as soon as the fields change.
///
/// Pure Dart with no package dependency so core and both apps share it.
String newClientRequestId([Random? random]) {
  final Random source = random ?? Random.secure();
  final List<int> bytes = List<int>.generate(16, (_) => source.nextInt(256));
  // Version 4 and RFC 4122 variant bits.
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String byteHex(int value) => value.toRadixString(16).padLeft(2, '0');
  String group(int start, int count) =>
      <int>[for (int i = start; i < start + count; i++) bytes[i]]
          .map(byteHex)
          .join();
  return '${group(0, 4)}-${group(4, 2)}-${group(6, 2)}-'
      '${group(8, 2)}-${group(10, 6)}';
}
