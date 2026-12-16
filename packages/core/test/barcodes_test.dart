import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

/// A shop's own barcode: what the form prints when a supplier's code is
/// missing. It has to be a real EAN-13, or the scanner at the till reads
/// nothing, and it must not repeat a code already in the catalogue.
void main() {
  test('a 12-digit body gets the check digit the standard asks for', () {
    expect(ean13('200000000001'), '2000000000015');
    expect(ean13('890123456789'), '8901234567890');
  });

  test('a generated code is a scannable EAN-13 in the store range', () {
    final String code = generateBarcode(seed: 7);

    expect(RegExp(r'^\d{13}$').hasMatch(code), isTrue);
    expect(code.startsWith('20'), isTrue, reason: 'a store-owned prefix');
    // The last digit is the check digit of the twelve before it.
    expect(code, ean13(code.substring(0, 12)));
  });

  test('a generated code never repeats one already on the shelf', () {
    final String first = generateBarcode(seed: 7);
    final String second = generateBarcode(seed: 7, taken: <String>{first});

    expect(second, isNot(first));
    expect(second, ean13(second.substring(0, 12)));
  });

  test('a code holds only digits, so every scanner and label can draw it', () {
    for (int seed = 0; seed < 20; seed++) {
      final String code = generateBarcode(seed: seed);
      expect(canPrintBarcode(code), isTrue, reason: 'seed $seed');
      expect(code.length, 13);
    }
  });
}
