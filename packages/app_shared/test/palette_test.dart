import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The three roles of a 60-30-10 page: the paper the app sits on, the card
/// that sits on the paper, and the brand blue spent on accents.
const List<Color> _neutrals = <Color>[
  BrandColor.paper,
  Color(0xFFF2EDE3), // quiet: rail, table headers
  BrandColor.paperEdge, // hairlines
];

const List<Color> _accent = <Color>[
  BrandColor.blue,
  Color(0xFF2F6BB0),
  Color(0xFF6E9FD6),
  Color(0xFFA9C7E8),
  Color(0xFFCBD9EA),
  Color(0xFFE9EEF5), // the pale tint, still the accent hue
];

/// How much of the frame each family covers, ignoring text and hairlines.
({double paper, double card, double accent}) _shares(Uint8List rgba) {
  int paper = 0;
  int card = 0;
  int accent = 0;

  for (int i = 0; i + 3 < rgba.length; i += 4) {
    final int r = rgba[i];
    final int g = rgba[i + 1];
    final int b = rgba[i + 2];

    double nearest(List<Color> family) {
      double best = double.infinity;
      for (final Color c in family) {
        final int cr = (c.r * 255).round();
        final int cg = (c.g * 255).round();
        final int cb = (c.b * 255).round();
        final double d =
            ((r - cr) * (r - cr) + (g - cg) * (g - cg) + (b - cb) * (b - cb))
                .toDouble();
        if (d < best) best = d;
      }
      return best;
    }

    final double dCard = nearest(<Color>[BrandColor.paperRaised]);
    final double dPaper = nearest(_neutrals);
    final double dAccent = nearest(_accent);

    if (dAccent < dPaper && dAccent < dCard) {
      accent++;
    } else if (dCard < dPaper) {
      card++;
    } else {
      paper++;
    }
  }

  final int total = paper + card + accent;
  return (paper: paper / total, card: card / total, accent: accent / total);
}

Widget _app(GlobalKey boundary) => ShadApp(
  theme: AppTheme.light(),
  home: RepaintBoundary(key: boundary, child: const AuthGate()),
);

void main() {
  test('the palette keeps three separate roles', () {
    final ShadColorScheme light = AppTheme.light().colorScheme;

    // Dominant paper, secondary card, accent blue: none doubles as another.
    expect(light.background, BrandColor.paper);
    expect(light.card, BrandColor.paperRaised);
    expect(light.primary, BrandColor.blue);
    expect(light.card, isNot(light.background));
    expect(light.card, isNot(light.primary));
    expect(light.background, isNot(light.primary));
  });

  testWidgets('the dashboard spends its colour 60-30-10', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final GlobalKey boundary = GlobalKey();
    await tester.pumpWidget(signedInApp(_app(boundary)));
    await tester.pumpAndSettle();

    final RenderRepaintBoundary frame = tester.renderObject(
      find.byKey(boundary),
    );
    final ui.Image? image = await tester.runAsync(() => frame.toImage());
    final ByteData? bytes = await tester.runAsync<ByteData?>(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    image?.dispose();

    final ({double paper, double card, double accent}) shares = _shares(
      bytes!.buffer.asUint8List(),
    );

    final String measured =
        'paper ${(shares.paper * 100).toStringAsFixed(1)}%, '
        'card ${(shares.card * 100).toStringAsFixed(1)}%, '
        'accent ${(shares.accent * 100).toStringAsFixed(1)}%';

    // The two neutrals carry the page, and they carry it in that order: the
    // page outranks the cards, and the cards outrank the accent. The floor is
    // measured on the dashboard, the densest page in the app: it leads its
    // cards there, but only just, which is what this lower bound records.
    expect(shares.paper, greaterThan(shares.card), reason: measured);
    expect(shares.card, greaterThan(shares.accent), reason: measured);
    expect(shares.paper, greaterThanOrEqualTo(0.44), reason: measured);
    expect(shares.card, greaterThanOrEqualTo(0.15), reason: measured);

    // The accent is a minority: the 10 % of 60-30-10, with room for a tinted
    // data series. A blue block the size of the stock hero would fail here.
    expect(shares.accent, lessThanOrEqualTo(0.16), reason: measured);
  });
}
