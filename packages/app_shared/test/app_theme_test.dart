import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  group('AppTheme', () {
    test('builds for both brightnesses', () {
      expect(AppTheme.light().brightness, Brightness.light);
      expect(AppTheme.dark().brightness, Brightness.dark);
    });

    test('uses the shadcn neutral palette', () {
      expect(
        AppTheme.light().colorScheme.background,
        const ShadNeutralColorScheme.light().background,
      );
      expect(
        AppTheme.dark().colorScheme.background,
        const ShadNeutralColorScheme.dark().background,
      );
    });

    test('shares one radius across components', () {
      expect(AppTheme.light().radius, AppTheme.radius);
      expect(AppTheme.dark().radius, AppTheme.radius);
    });

    test('spacing steps are ordered', () {
      expect(Space.xs, lessThan(Space.sm));
      expect(Space.sm, lessThan(Space.md));
      expect(Space.md, lessThan(Space.lg));
      expect(Space.lg, lessThan(Space.xl));
    });
  });
}
