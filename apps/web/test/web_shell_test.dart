import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `flutter test` may run from the repository root or from `apps/web`, so the
/// test accepts either working directory.
File _webAsset(String name) {
  for (final String root in <String>['web', 'apps/web/web']) {
    final File file = File('$root/$name');
    if (file.existsSync()) return file;
  }
  throw StateError('web/$name not found from ${Directory.current.path}');
}

void main() {
  test('the web shell declares English and the paper theme colour', () {
    final String html = _webAsset('index.html').readAsStringSync();

    expect(html, contains('<html lang="en">'));
    expect(html, contains('<meta name="theme-color" content="#F7F3EB">'));
    expect(html, contains('<meta name="color-scheme" content="light">'));
    // Both the page and the static splash start on paper before Flutter paints.
    expect(
      RegExp(r'background:\s*#F7F3EB').allMatches(html).length,
      greaterThanOrEqualTo(2),
    );
    expect(html, isNot(contains('content="#07366E"')));
    // The deliberate viewport-fit note and scripts are still in place.
    expect(html, contains('viewport-fit=cover'));
    expect(html, contains('src="splash.js"'));
    expect(html, contains('src="flutter_bootstrap.js"'));
  });

  test('the web manifest starts on paper in light mode', () {
    final Object? decoded = jsonDecode(
      _webAsset('manifest.json').readAsStringSync(),
    );
    expect(decoded, isA<Map<String, Object?>>());
    final Map<String, Object?> manifest = decoded! as Map<String, Object?>;
    expect(manifest['theme_color'], '#F7F3EB');
    expect(manifest['background_color'], '#F7F3EB');
  });
}
