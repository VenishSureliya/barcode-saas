import 'package:app_shared/app_shared.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('greetingFor', () {
    test('says good morning before noon', () {
      expect(greetingFor(DateTime(2026, 11, 28)), 'Good morning');
      expect(greetingFor(DateTime(2026, 11, 28, 11, 59)), 'Good morning');
    });

    test('says good afternoon from noon to 17:00', () {
      expect(greetingFor(DateTime(2026, 11, 28, 12)), 'Good afternoon');
      expect(greetingFor(DateTime(2026, 11, 28, 16, 59)), 'Good afternoon');
    });

    test('says good evening from 17:00', () {
      expect(greetingFor(DateTime(2026, 11, 28, 17)), 'Good evening');
      expect(greetingFor(DateTime(2026, 11, 28, 23, 59)), 'Good evening');
    });
  });
}
