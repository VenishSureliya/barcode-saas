import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('formatPaise', () {
    test('groups rupees the Indian way', () {
      expect(formatPaise(449700), '₹4,497');
      expect(formatPaise(12345600), '₹1,23,456');
      expect(formatPaise(1110000000), '₹1,11,00,000');
    });

    test('keeps paise only when they are not zero', () {
      expect(formatPaise(99900), '₹999');
      expect(formatPaise(99950), '₹999.50');
      expect(formatPaise(99905), '₹999.05');
    });

    test('handles zero, negatives and small amounts', () {
      expect(formatPaise(0), '₹0');
      expect(formatPaise(-45000), '-₹450');
      expect(formatPaise(50), '₹0.50');
    });
  });

  group('compactPaise', () {
    test('uses crore, lakh and thousand', () {
      expect(compactPaise(1110000000), '₹1.11Cr');
      expect(compactPaise(48723500), '₹4.9L');
      expect(compactPaise(1200000), '₹12k');
      expect(compactPaise(45000), '₹450');
    });
  });

  group('formatQty', () {
    test('drops a zero fraction and keeps a real one', () {
      expect(formatQty(3), '3');
      expect(formatQty(2.5), '2.5');
      expect(formatQty(2.05), '2.05');
      expect(formatQty(2.10), '2.1');
    });
  });
}
