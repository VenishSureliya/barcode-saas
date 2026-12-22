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

    test('uses the brand palette', () {
      final ShadColorScheme light = AppTheme.light().colorScheme;
      expect(light.primary, BrandColor.blue);
      expect(light.destructive, BrandColor.red);
      expect(light.background, BrandColor.paper);
      expect(light.card, BrandColor.paperRaised);
      expect(light.foreground, BrandColor.paperInk);

      final ShadColorScheme dark = AppTheme.dark().colorScheme;
      expect(dark.primary, BrandColor.blueOnDark);
      expect(dark.destructive, BrandColor.red);
    });

    test('shares one radius across components', () {
      expect(AppTheme.light().radius, AppTheme.radius);
      expect(AppTheme.dark().radius, AppTheme.radius);
    });

    test('every control shares one height, field or button', () {
      expect(AppTheme.controlHeight, 48);
      for (final ShadThemeData theme in <ShadThemeData>[
        AppTheme.light(),
        AppTheme.dark(),
      ]) {
        for (final ShadButtonTheme buttons in <ShadButtonTheme>[
          theme.primaryButtonTheme,
          theme.secondaryButtonTheme,
          theme.destructiveButtonTheme,
          theme.outlineButtonTheme,
          theme.ghostButtonTheme,
          theme.linkButtonTheme,
        ]) {
          expect(buttons.height, AppTheme.controlHeight);
        }
        expect(theme.inputTheme.constraints?.minHeight, AppTheme.controlHeight);
        expect(
          theme.inputTheme.padding,
          const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: AppTheme.inputVerticalPadding,
          ),
        );
        expect(theme.inputTheme.style?.height, AppTheme.inputLineHeight);
        expect(
          theme.inputTheme.placeholderStyle?.height,
          AppTheme.inputLineHeight,
        );
        expect(theme.buttonSizesTheme.icon?.height, AppTheme.controlHeight);
        expect(theme.buttonSizesTheme.icon?.width, AppTheme.controlHeight);
      }
    });

    test('every control paints a squircle, not a rounded rectangle', () {
      for (final ShadThemeData theme in <ShadThemeData>[
        AppTheme.light(),
        AppTheme.dark(),
      ]) {
        final List<ShadDecoration?> decorations = <ShadDecoration?>[
          theme.primaryButtonTheme.decoration,
          theme.secondaryButtonTheme.decoration,
          theme.destructiveButtonTheme.decoration,
          theme.outlineButtonTheme.decoration,
          theme.ghostButtonTheme.decoration,
          theme.linkButtonTheme.decoration,
          theme.inputTheme.decoration,
          theme.switchTheme.decoration,
          theme.checkboxTheme.decoration,
          theme.tooltipTheme.decoration,
        ];

        for (final ShadDecoration? decoration in decorations) {
          expect(decoration, isNotNull);
          expect(decoration!.border, isA<ShadRoundedSuperellipseBorder>());
        }

        // The package paints the outward focus ring as an RRect only, so the
        // ring is drawn as a squircle focused border instead.
        expect(
          theme.inputTheme.decoration!.secondaryFocusedBorder,
          ShadBorder.none,
        );
        expect(
          theme.primaryButtonTheme.decoration!.secondaryFocusedBorder,
          ShadBorder.none,
        );
        expect(
          theme.primaryButtonTheme.decoration!.focusedBorder,
          isA<ShadRoundedSuperellipseBorder>(),
        );
      }
    });

    test('the surface helper paints a squircle', () {
      final ShapeDecoration surface = AppTheme.surface(
        color: BrandColor.paperRaised,
        borderColor: BrandColor.paperEdge,
      );

      expect(surface.color, BrandColor.paperRaised);
      expect(surface.shape, isA<RoundedSuperellipseBorder>());
      final RoundedSuperellipseBorder shape =
          surface.shape as RoundedSuperellipseBorder;
      expect(shape.borderRadius, AppTheme.panelRadius);
      expect(shape.side.color, BrandColor.paperEdge);
      expect(shape.side.width, 1);
    });

    test('spacing steps are ordered', () {
      expect(Space.xs, lessThan(Space.sm));
      expect(Space.sm, lessThan(Space.md));
      expect(Space.md, lessThan(Space.lg));
      expect(Space.lg, lessThan(Space.xl));
    });
  });
}
