import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Hover fills used to fade in from `const Color(0x00000000)` — transparent
/// *black*. [Color.lerp] walks the channels as well as the alpha, so the first
/// frames of every hover were a dark, muddy frame on the light paper: the blink,
/// visible in the light theme and invisible in the dark one.
void main() {
  test('a hidden colour keeps its hue and only drops its alpha', () {
    final ShadColorScheme scheme = AppTheme.light().colorScheme;

    for (final Color colour in <Color>[
      scheme.accent,
      scheme.primary,
      scheme.ring,
      scheme.card,
    ]) {
      final Color hidden = AppTheme.hidden(colour);
      expect(hidden.a, 0, reason: 'nothing is painted at rest');
      expect(hidden.r, colour.r);
      expect(hidden.g, colour.g);
      expect(hidden.b, colour.b);
    }
  });

  test('a hover fade never passes through black', () {
    final Color accent = AppTheme.light().colorScheme.accent;

    // Halfway through the fade the colour is the hover tint at half strength,
    // which is what a fade should look like.
    final Color midway = Color.lerp(AppTheme.hidden(accent), accent, .5)!;
    expect(midway.r, closeTo(accent.r, .001));
    expect(midway.g, closeTo(accent.g, .001));
    expect(midway.b, closeTo(accent.b, .001));
    expect(midway.a, closeTo(.5, .01));

    // From transparent black it is a dark frame instead: the regression this
    // guards.
    final Color muddy = Color.lerp(const Color(0x00000000), accent, .5)!;
    expect(muddy.r, lessThan(accent.r - .2));
    expect(muddy.g, lessThan(accent.g - .2));
    expect(muddy.b, lessThan(accent.b - .2));
  });
}
