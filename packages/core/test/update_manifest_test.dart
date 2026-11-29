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
  });
}
