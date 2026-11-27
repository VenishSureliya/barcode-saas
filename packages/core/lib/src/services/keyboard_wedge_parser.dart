/// Turns scanner keystrokes into complete barcode values.
///
/// USB and Bluetooth scan guns act as keyboards: they type the barcode and
/// then press Enter. This parser is pure Dart so it can be unit tested without
/// a Flutter binding, and it works identically on every target.
class KeyboardWedgeParser {
  KeyboardWedgeParser({
    this.maxLength = 128,
    this.idleTimeout = const Duration(milliseconds: 600),
  });

  /// Longest plausible barcode. Reaching it flushes the buffer so an endless
  /// keyboard stream can never grow unbounded.
  final int maxLength;

  /// A gap longer than this means the previous input was human typing, not a
  /// scan, so the partial buffer is discarded.
  final Duration idleTimeout;

  final StringBuffer _buffer = StringBuffer();
  DateTime? _lastCharacterAt;

  bool get hasPendingInput => _buffer.isNotEmpty;

  /// Feeds one character. Returns the completed barcode when Enter (or
  /// [maxLength]) is reached, otherwise `null`.
  String? feed(String character, {DateTime? now}) {
    final at = now ?? DateTime.now();

    if (character == '\n' || character == '\r') {
      return _flush();
    }

    final last = _lastCharacterAt;
    if (last != null && at.difference(last) > idleTimeout) {
      _buffer.clear();
    }

    _lastCharacterAt = at;
    _buffer.write(character);

    if (_buffer.length >= maxLength) {
      return _flush();
    }
    return null;
  }

  /// Clears any partial input, e.g. when the app loses focus.
  void reset() {
    _buffer.clear();
    _lastCharacterAt = null;
  }

  String? _flush() {
    final value = _buffer.toString().trim();
    reset();
    return value.isEmpty ? null : value;
  }
}
