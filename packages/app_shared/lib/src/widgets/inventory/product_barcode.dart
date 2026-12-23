import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// A scannable Code 128 strip for a product's barcode, with the digits below.
///
/// The bars always paint ink on a light plate, even in the dark theme, so the
/// code stays readable by a physical scanner. It uses the same code-128
/// encoder as the printed label sheets and the receipt PDF.
class ProductBarcode extends StatelessWidget {
  const ProductBarcode({required this.code, super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      container: true,
      image: true,
      label: 'Barcode $code',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DecoratedBox(
              decoration: ShapeDecoration(
                color: BrandColor.paperRaised,
                shape: AppTheme.squircle(radius: AppTheme.radius),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg,
                  vertical: Space.md,
                ),
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final double width = constraints.maxWidth.isFinite
                        ? constraints.maxWidth
                        : 260;
                    return SizedBox(
                      width: width,
                      height: 64,
                      child: CustomPaint(
                        painter: _BarcodePainter(
                          code: code,
                          color: BrandColor.paperInk,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              code,
              textAlign: TextAlign.center,
              style: theme.figure.copyWith(
                letterSpacing: 1.4,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter({required this.code, required this.color});

  final String code;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Iterable<BarcodeElement> bars = Barcode.code128().make(
      code,
      width: size.width,
      height: size.height,
    );
    final Paint ink = Paint()..color = color;
    for (final BarcodeElement element in bars) {
      if (element is! BarcodeBar || !element.black) continue;
      canvas.drawRect(
        Rect.fromLTWH(
          element.left,
          element.top,
          math.max(0.5, element.width),
          element.height,
        ),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) =>
      old.code != code || old.color != color;
}
