import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('newClientRequestId', () {
    test('returns a lowercase UUID v4', () {
      final RegExp uuidV4 = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
        r'[0-9a-f]{12}$',
      );
      for (int i = 0; i < 20; i++) {
        expect(newClientRequestId(), matches(uuidV4));
      }
    });

    test('each call produces a fresh id', () {
      final Set<String> ids = <String>{
        for (int i = 0; i < 100; i++) newClientRequestId(),
      };
      expect(ids, hasLength(100));
    });
  });
}
