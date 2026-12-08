/// A sheet of A4 labels, drawn on the device.
///
/// The barcode is produced by the same encoder for the preview and the PDF, so
/// what is checked on screen is what comes out of the printer. The file embeds
/// the Geist face for the rupee sign, and every page is filled in reading
/// order: three columns, eight rows, [labelsPerSheet] labels a sheet.
library;

import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:barcode/barcode.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../pdf/geist_font.dart';

const double _margin = 12 * PdfPageFormat.mm;
const double _gap = 2 * PdfPageFormat.mm;

/// Builds one PDF with as many A4 sheets as [plan] fills.
///
/// [font] is injectable so a test can build the document without the asset; the
/// app always passes [loadGeistFont]'s answer.
Future<Uint8List> buildLabelPdf({
  required LabelPlan plan,
  required pw.Font font,
  String? businessName,
}) async {
  final pw.Document document = pw.Document(
    title: 'Barcode labels',
    author: businessName,
  );
  if (plan.isEmpty) {
    throw ArgumentError('A label sheet needs at least one label.');
  }
  final pw.ThemeData theme = pw.ThemeData.withFont(base: font, bold: font);

  const PdfPageFormat a4 = PdfPageFormat.a4;
  final double labelWidth =
      (a4.width - _margin * 2 - _gap * (labelColumns - 1)) / labelColumns;
  final double labelHeight =
      (a4.height - _margin * 2 - _gap * (labelRows - 1)) / labelRows;

  for (final List<Product> page in plan.pages) {
    document.addPage(
      pw.Page(
        pageFormat: a4,
        margin: const pw.EdgeInsets.all(_margin),
        theme: theme,
        build: (pw.Context context) {
          return pw.Column(
            children: <pw.Widget>[
              for (int row = 0; row < labelRows; row++)
                pw.Row(
                  children: <pw.Widget>[
                    for (int column = 0; column < labelColumns; column++)
                      _cell(
                        index: row * labelColumns + column,
                        page: page,
                        width: labelWidth,
                        height: labelHeight,
                        lastColumn: column == labelColumns - 1,
                        lastRow: row == labelRows - 1,
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  return document.save();
}

pw.Widget _cell({
  required int index,
  required List<Product> page,
  required double width,
  required double height,
  required bool lastColumn,
  required bool lastRow,
}) {
  final pw.EdgeInsets pad = pw.EdgeInsets.only(
    right: lastColumn ? 0 : _gap,
    bottom: lastRow ? 0 : _gap,
  );
  if (index >= page.length) {
    return pw.Container(width: width, height: height, padding: pad);
  }
  return pw.Container(
    width: width,
    height: height,
    padding: pad,
    child: pw.Container(
      padding: const pw.EdgeInsets.all(5),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400, width: 0.4),
      ),
      child: _label(page[index], width, height),
    ),
  );
}

pw.Widget _label(Product product, double width, double height) {
  final String code = product.barcode!.trim();
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pw.Text(
        product.name,
        maxLines: 2,
        overflow: pw.TextOverflow.clip,
        style: const pw.TextStyle(fontSize: 8, height: 1.1),
      ),
      pw.SizedBox(height: 1),
      pw.Text(
        formatPaise(product.pricePaise),
        style: const pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
      ),
      pw.Spacer(),
      pw.BarcodeWidget(
        data: code,
        barcode: Barcode.code128(),
        width: width - 10,
        height: height * 0.3,
        drawText: false,
        // A quiet zone the scanner can find. Code 128 wants ten modules on
        // each side; the six points here are in addition to the cell padding
        // and are what a phone camera needs on a glossy shelf edge.
        padding: const pw.EdgeInsets.symmetric(horizontal: 6),
      ),
      pw.SizedBox(height: 1),
      pw.Text(
        code,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 6, letterSpacing: 0.4),
      ),
    ],
  );
}

/// Hands the sheets to the platform: the share sheet on Android, a file
/// download in the browser. Sharing a file keeps printing available without
/// making the app depend on a CDN, exactly as the receipt does.
Future<void> shareLabels({
  required LabelPlan plan,
  String? businessName,
}) async {
  final pw.Font font = await loadGeistFont();
  final Uint8List bytes = await buildLabelPdf(
    plan: plan,
    font: font,
    businessName: businessName,
  );
  await Printing.sharePdf(
    bytes: bytes,
    filename: 'barcode-labels.pdf',
    subject: 'Barcode labels${businessName == null ? '' : ' · $businessName'}',
  );
}
