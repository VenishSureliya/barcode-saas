/// A drawing of the A4 sheet, not a second implementation of the PDF.
///
/// The preview shows the geometry that will print: three columns, eight rows,
/// quiet label cells, the price, the code and its bars. Text in the drawing is
/// small on purpose, so the readable answer lives in the surrounding copy and
/// the [Semantics] label; the picture is the shape, not the source of truth.
library;

import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:barcode/barcode.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';

class LabelSheetPreview extends StatelessWidget {
  const LabelSheetPreview({
    required this.products,
    required this.pageCount,
    super.key,
  });

  /// The labels on the first sheet, in reading order.
  final List<Product> products;

  /// How many sheets the whole plan fills. Only the first is drawn.
  final int pageCount;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String names = products
        .take(5)
        .map((Product product) => product.name)
        .join(', ');
    final String more = products.length > 5 ? ', and more' : '';
    final String sheets = pageCount > 1
        ? ' on the first of $pageCount sheets'
        : '';

    return Semantics(
      container: true,
      image: true,
      label:
          'A4 preview with ${products.length} '
          '${products.length == 1 ? 'label' : 'labels'}$sheets. '
          '$names$more.',
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AspectRatio(
            aspectRatio: 210 / 297,
            child: CustomPaint(
              painter: _SheetPainter(
                products: products,
                card: theme.colorScheme.card,
                border: theme.colorScheme.border,
                text: theme.fg,
                muted: theme.colorScheme.mutedForeground,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter({
    required this.products,
    required this.card,
    required this.border,
    required this.text,
    required this.muted,
  });

  final List<Product> products;
  final Color card;
  final Color border;
  final Color text;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect sheet = Offset.zero & size;
    canvas.drawRect(sheet, Paint()..color = card);

    final Paint hairline = Paint()
      ..color = border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRect(sheet.deflate(0.5), hairline);

    final double cellWidth = size.width / labelColumns;
    final double cellHeight = size.height / labelRows;

    for (int row = 0; row < labelRows; row++) {
      for (int column = 0; column < labelColumns; column++) {
        final Rect cell = Rect.fromLTWH(
          column * cellWidth,
          row * cellHeight,
          cellWidth,
          cellHeight,
        );
        final int index = row * labelColumns + column;
        canvas.drawLine(
          Offset(cell.right, cell.top),
          cell.bottomRight,
          hairline,
        );
        canvas.drawLine(
          Offset(cell.left, cell.bottom),
          cell.bottomRight,
          hairline,
        );
        if (index < products.length) {
          _label(canvas, cell, products[index]);
        }
      }
    }
  }

  void _label(Canvas canvas, Rect cell, Product product) {
    final double scale = cell.width / 116;
    final Rect inner = cell.deflate(cell.width * 0.06);
    final double nameSize = math.max(4.6, 5.4 * scale);
    final double priceSize = math.max(5.5, 6.6 * scale);
    final double codeSize = math.max(3.6, 4.2 * scale);

    double top = inner.top;
    final double nameHeight = _line(
      canvas,
      product.name,
      Offset(inner.left, top),
      inner.width,
      nameSize,
      text,
      maxLines: 2,
    );
    top += nameHeight + inner.height * 0.02;
    final double priceHeight = _line(
      canvas,
      formatPaise(product.pricePaise),
      Offset(inner.left, top),
      inner.width,
      priceSize,
      text,
      bold: true,
    );
    top += priceHeight;

    final String code = product.barcode!.trim();
    final double codeHeight = _line(
      canvas,
      code,
      Offset(inner.left, inner.bottom - codeSize * 1.5),
      inner.width,
      codeSize,
      muted,
      align: TextAlign.center,
    );

    final double barHeight = math.min(
      inner.height * 0.36,
      inner.bottom - codeHeight - top - inner.height * 0.06,
    );
    if (barHeight <= 2) return;

    final Iterable<BarcodeElement> bars = Barcode.code128().make(
      code,
      width: inner.width,
      height: barHeight,
    );
    final double barTop = inner.bottom - codeHeight - barHeight;
    final Paint ink = Paint()..color = text;
    for (final BarcodeElement element in bars) {
      if (element is! BarcodeBar || !element.black) continue;
      canvas.drawRect(
        Rect.fromLTWH(
          inner.left + element.left,
          barTop + element.top,
          math.max(0.5, element.width),
          element.height,
        ),
        ink,
      );
    }
  }

  /// Draws one run of text and returns the height it used.
  ///
  /// A name may take two lines, as it does in the PDF, so the preview cannot
  /// promise a shorter label than the printer produces.
  double _line(
    Canvas canvas,
    String value,
    Offset at,
    double maxWidth,
    double fontSize,
    Color color, {
    bool bold = false,
    TextAlign align = TextAlign.left,
    int maxLines = 1,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
          height: 1.15,
        ),
      ),
      maxLines: maxLines,
      ellipsis: '…',
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, at);
    return painter.height;
  }

  @override
  bool shouldRepaint(covariant _SheetPainter old) =>
      old.products != products ||
      old.card != card ||
      old.border != border ||
      old.text != text ||
      old.muted != muted;
}
