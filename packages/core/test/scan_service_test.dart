import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('ScanServiceController', () {
    late ScanServiceController service;

    setUp(() => service = ScanServiceController());
    tearDown(() => service.dispose());

    test('normalises gun input and tags the source', () async {
      final Future<ScanEvent> next = service.scans.first;
      service.reportGunScan('  12345\r\n');
      final ScanEvent event = await next;

      expect(event.value, '12345');
      expect(event.source, ScanSource.gun);
    });

    test('camera and gun scans arrive on the same stream', () async {
      final List<ScanEvent> events = <ScanEvent>[];
      final sub = service.scans.listen(events.add);

      service.reportGunScan('GUN-1');
      service.reportCameraScan('CAM-1');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(events.map((ScanEvent e) => e.value), <String>['GUN-1', 'CAM-1']);
      expect(events.map((ScanEvent e) => e.source), <ScanSource>[
        ScanSource.gun,
        ScanSource.camera,
      ]);
      await sub.cancel();
    });

    test('deduplicates a double trigger pull', () async {
      final List<ScanEvent> events = <ScanEvent>[];
      final sub = service.scans.listen(events.add);

      service.reportGunScan('ABC');
      service.reportGunScan('ABC');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(events, hasLength(1));
      await sub.cancel();
    });

    test('ignores empty input', () async {
      final List<ScanEvent> events = <ScanEvent>[];
      final sub = service.scans.listen(events.add);

      service.reportGunScan('   \n');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(events, isEmpty);
      await sub.cancel();
    });
  });

  group('KeyboardWedgeParser', () {
    test('completes a scan on Enter', () {
      final parser = KeyboardWedgeParser();

      expect(parser.feed('9'), isNull);
      expect(parser.feed('8'), isNull);
      expect(parser.feed('\n'), '98');
      expect(parser.hasPendingInput, isFalse);
    });

    test('completes when max length is reached', () {
      final parser = KeyboardWedgeParser(maxLength: 3);

      expect(parser.feed('A'), isNull);
      expect(parser.feed('B'), isNull);
      expect(parser.feed('C'), 'ABC');
    });

    test('drops human typing after a pause', () {
      final parser = KeyboardWedgeParser(
        idleTimeout: const Duration(milliseconds: 100),
      );
      final DateTime start = DateTime(2026);

      parser.feed('X', now: start);
      parser.feed('Y', now: start.add(const Duration(milliseconds: 500)));
      final String? completed = parser.feed(
        '\n',
        now: start.add(const Duration(milliseconds: 510)),
      );

      expect(completed, 'Y');
    });
  });
}
