import 'package:app_shared/app_shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppTheme', () {
    test('builds for both brightnesses', () {
      expect(AppTheme.light().brightness, Brightness.light);
      expect(AppTheme.dark().brightness, Brightness.dark);
    });

    test('uses Astryx body surface tokens', () {
      final ThemeData light = AppTheme.light();

      expect(light.scaffoldBackgroundColor, Astryx.light.backgroundBody);
      expect(light.colorScheme.onSurface, Astryx.light.textPrimary);
    });

    test('touch ramp is larger than the desktop ramp', () {
      final double desktop = AppTheme.light().textTheme.bodyLarge!.fontSize!;
      final double touch = AppTheme.light(touch: true)
          .textTheme
          .bodyLarge!
          .fontSize!;

      expect(touch, greaterThan(desktop));
      expect(desktop, AstryxType.desktop.base);
      expect(touch, AstryxType.touch.base);
    });
  });
}
