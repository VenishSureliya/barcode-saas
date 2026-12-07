/// The receipt as a document a customer can be handed or sent.
///
/// It is built from the stored sale, never from today's catalogue: prices,
/// costs and the total are the ones that applied when the sale was recorded.
/// The typeface is embedded in the file, because a receipt that prints in a
/// fallback font - or not at all - is worse than no receipt.
library;

import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const String receiptFontAsset = 'packages/app_shared/assets/fonts/Geist.ttf';

/// The business name and, if it has one, the outlet's address.
class ReceiptHeader {
  const ReceiptHeader({required this.businessName, this.outletAddress});

  final String businessName;
  final String? outletAddress;
}

Future<pw.Font> loadReceiptFont() async {
  final ByteData data = await rootBundle.load(receiptFontAsset);
  return pw.Font.ttf(data);
}

/// Builds the PDF bytes for one bill.
///
/// [font] is injectable so a test can build the document without loading an
/// asset; the app always passes [loadReceiptFont]'s answer.
Future<Uint8List> buildReceiptPdf({
  required Bill bill,
  required ReceiptHeader header,
  required pw.Font font,
}) async {
  final pw.Document document = pw.Document(
    title: 'Receipt ${_shortId(bill.id)}',
    author: header.businessName,
  );
  final pw.ThemeData theme = pw.ThemeData.withFont(base: font, bold: font);

  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      theme: theme,
      build: (pw.Context context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Text(
              header.businessName,
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
            if (header.outletAddress case final String address)
              pw.Text(address, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 10),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text(
                  'Receipt ${_shortId(bill.id)}',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.Text(
                  _stamp(bill.soldAt),
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ],
            ),
            pw.Text(
              '${bill.outletName}'
              '${bill.paymentMethod == null ? '' : ' · ${bill.paymentMethod}'}',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 12),
            pw.Divider(thickness: 0.6),
            pw.SizedBox(height: 4),
            _linesTable(bill),
            pw.SizedBox(height: 8),
            pw.Divider(thickness: 0.6),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text(
                  'Total',
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  formatPaise(bill.totalPaise),
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              '${formatQty(bill.items)} items',
              style: const pw.TextStyle(fontSize: 9),
            ),
            pw.Spacer(),
            pw.Text('Thank you.', style: const pw.TextStyle(fontSize: 9)),
          ],
        );
      },
    ),
  );

  return document.save();
}

pw.Widget _linesTable(Bill bill) {
  const pw.TextStyle small = pw.TextStyle(fontSize: 9);
  return pw.Table(
    columnWidths: <int, pw.TableColumnWidth>{
      0: const pw.FlexColumnWidth(5),
      1: const pw.FlexColumnWidth(2.2),
      2: const pw.FlexColumnWidth(2),
    },
    children: <pw.TableRow>[
      for (final BillLine line in bill.lines)
        pw.TableRow(
          children: <pw.Widget>[
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Text(line.productName, style: small),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Text(
                '${formatQty(line.qty)} ${line.unit} × '
                '${formatPaise(line.unitPricePaise)}',
                style: small,
                textAlign: pw.TextAlign.right,
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 3),
              child: pw.Text(
                formatPaise(line.totalPaise),
                style: small,
                textAlign: pw.TextAlign.right,
              ),
            ),
          ],
        ),
    ],
  );
}

/// Hands the receipt to the platform: the share sheet on Android (messages,
/// mail, a printer app) and a file download in the browser.
///
/// `sharePdf` is used rather than `layoutPdf` because the browser's print
/// preview pulls pdf.js from a CDN, which would make a receipt depend on a
/// third-party script being reachable. Sharing the file keeps the app working
/// offline and still gives the person a printer if they want one.
Future<void> shareReceipt({
  required Bill bill,
  required ReceiptHeader header,
}) async {
  final pw.Font font = await loadReceiptFont();
  final Uint8List bytes = await buildReceiptPdf(
    bill: bill,
    header: header,
    font: font,
  );
  await Printing.sharePdf(
    bytes: bytes,
    filename: 'receipt-${_shortId(bill.id)}.pdf',
    subject: 'Receipt ${_shortId(bill.id)} · ${header.businessName}',
  );
}

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _stamp(DateTime at) {
  final String hour = at.hour.toString().padLeft(2, '0');
  final String minute = at.minute.toString().padLeft(2, '0');
  return '${at.day} ${_months[at.month - 1]} ${at.year}, $hour:$minute';
}

String _shortId(String id) => shortSaleId(id);
