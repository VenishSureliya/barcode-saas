import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  Map<String, dynamic> valid() => <String, dynamic>{
    'versionName': '0.1.0',
    'versionCode': 4,
    'apkUrl': 'https://example.com/stockly.apk',
    'sha256': 'a' * 64,
    'sizeBytes': 17720902,
    'notes': 'Faster scanning',
  };

  group('UpdateManifest', () {
    test('reads a well-formed latest.json', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(valid());

      expect(manifest.versionName, '0.1.0');
      expect(manifest.versionCode, 4);
      expect(manifest.sha256, 'a' * 64);
      expect(manifest.notes, 'Faster scanning');
      expect(manifest.sizeLabel, '16.9 MB');
    });

    test('refuses a download that is not https', () {
      final Map<String, dynamic> json = valid()..['apkUrl'] = 'http://x/apk';

      expect(() => UpdateManifest.fromJson(json), throwsFormatException);
    });

    test('refuses a fingerprint that is not 64 hex characters', () {
      final Map<String, dynamic> json = valid()..['sha256'] = 'abc';

      expect(() => UpdateManifest.fromJson(json), throwsFormatException);
    });

    test('refuses a missing version code', () {
      final Map<String, dynamic> json = valid()..remove('versionCode');

      expect(() => UpdateManifest.fromJson(json), throwsFormatException);
    });

    test('compares version codes, not names', () {
      final UpdateManifest newer = UpdateManifest(
        versionName: '0.1.0',
        versionCode: 4,
        apkUrl: 'https://example.com/stockly.apk',
        sha256: 'a' * 64,
      );

      expect(newer.isNewerThan(3), isTrue);
      expect(newer.isNewerThan(4), isFalse);
    });

    test('omits the size when the manifest did not state one', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(valid());

      expect(manifest.sizeLabel, isNotEmpty);
      expect(
        UpdateManifest.fromJson(valid()..remove('sizeBytes')).sizeLabel,
        isEmpty,
      );
    });

    test('a skipped version sees every newer release, newest first', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(
        valid()
          ..['versionCode'] = 12
          ..['releases'] = <Map<String, dynamic>>[
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 9,
              'notes': 'Nine',
            },
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 10,
              'notes': 'Ten',
            },
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 11,
              'notes': 'Eleven',
            },
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 12,
              'notes': 'Twelve',
            },
          ],
      );

      expect(
        manifest.notesSince(10).map((ReleaseNote n) => n.versionCode),
        <int>[12, 11],
      );
      expect(manifest.notesSince(11).single.label, '0.1.0+12');
      // The manifest's own note describes its own version.
      expect(manifest.notesSince(11).single.notes, 'Faster scanning');
      expect(manifest.notesSince(12), isEmpty);
    });

    test('a manifest without a history still describes itself', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(valid());

      final List<ReleaseNote> pending = manifest.notesSince(3);
      expect(pending.single.label, '0.1.0+4');
      expect(pending.single.notes, 'Faster scanning');
      expect(manifest.notesSince(4), isEmpty);
    });

    test('one malformed history entry does not reject the update', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(
        valid()
          ..['versionCode'] = 12
          ..['releases'] = <Object?>[
            <String, dynamic>{'notes': 'No version code'},
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 10,
              'notes': 'Ten',
            },
            'not an object',
          ],
      );

      expect(
        manifest.notesSince(8).map((ReleaseNote n) => n.versionCode),
        <int>[12, 10],
      );
    });

    test('a tag ahead of the manifest is not claimed by its APK', () {
      final UpdateManifest manifest = UpdateManifest.fromJson(
        valid()
          ..['versionCode'] = 12
          ..['releases'] = <Map<String, dynamic>>[
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 11,
              'notes': 'Eleven',
            },
            <String, dynamic>{
              'versionName': '0.1.0',
              'versionCode': 13,
              'notes': 'Thirteen never shipped',
            },
          ],
      );

      expect(
        manifest.notesSince(10).map((ReleaseNote n) => n.versionCode),
        <int>[12, 11],
      );
    });
  });
}
