/// The receipt as a document a customer can be handed or sent.
///
/// It is built from the stored sale, never from today's catalogue: prices,
/// costs and the total are the ones that applied when the sale was recorded.
/// The layout is the classic cash-receipt slip: centred shop heading, star
/// rules, a two-column description/price list, a bold total, the sale's own
/// reference details, a thank-you and a scannable barcode. The typeface is
/// embedded in the file, because a receipt that prints in a fallback font - or
/// not at all - is worse than no receipt.
library;

import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:barcode/barcode.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../pdf/geist_font.dart';

/// The business name and, if it has one, the outlet's address.
class ReceiptHeader {
  const ReceiptHeader({required this.businessName, this.outletAddress});

  final String businessName;
  final String? outletAddress;
}

/// Builds the PDF bytes for one bill.
///
/// [font] is injectable so a test can build the document without loading an
/// asset; the app always passes [loadGeistFont]'s answer.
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
  final String address = header.outletAddress?.trim() ?? '';

  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 28),
      theme: theme,
      build: (pw.Context context) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Text(
              header.businessName.toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 17,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              address.isNotEmpty ? address : bill.outletName,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9.5),
            ),
            pw.SizedBox(height: 12),
            _starRule(),
            pw.SizedBox(height: 8),
            pw.Text(
              _receiptTitle(bill),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
            pw.SizedBox(height: 8),
            _starRule(),
            pw.SizedBox(height: 10),
            pw.Row(
              children: <pw.Widget>[
                pw.Expanded(
                  child: pw.Text(
                    'Description',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Text(
                  'Price',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 5),
            _linesList(bill),
            pw.SizedBox(height: 8),
            _starRule(),
            pw.SizedBox(height: 8),
            pw.Row(
              children: <pw.Widget>[
                pw.Expanded(
                  child: pw.Text(
                    'Total',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Text(
                  formatPaise(bill.totalPaise),
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            _metaRow('Items', formatQty(bill.items)),
            if (bill.paymentMethod case final String method)
              _metaRow('Payment', method),
            pw.SizedBox(height: 8),
            _starRule(),
            pw.SizedBox(height: 6),
            _metaRow('Bill no.', '#${_shortId(bill.id)}'),
            _metaRow('Date', _stamp(bill.soldAt)),
            _metaRow('Outlet', bill.outletName),
            if (bill.cancelled) _metaRow('Status', 'CANCELLED'),
            pw.SizedBox(height: 8),
            _starRule(),
            pw.SizedBox(height: 10),
            pw.Text(
              'THANK YOU!',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.4,
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Center(
              child: pw.BarcodeWidget(
                data: _shortId(bill.id),
                barcode: Barcode.code128(),
                width: 210,
                height: 42,
                drawText: false,
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ],
        );
      },
    ),
  );

  return document.save();
}

String _receiptTitle(Bill bill) {
  final String method = (bill.paymentMethod ?? 'cash').trim().toUpperCase();
  return bill.cancelled ? '$method RECEIPT - CANCELLED' : '$method RECEIPT';
}

/// A star rule across the whole slip, matching the reference receipt.
pw.Widget _starRule() {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: <pw.Widget>[
      for (int i = 0; i < 24; i++)
        pw.Text('*', style: const pw.TextStyle(fontSize: 9)),
    ],
  );
}

pw.Widget _linesList(Bill bill) {
  const pw.TextStyle small = pw.TextStyle(fontSize: 10);
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      for (final BillLine line in bill.lines)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 2),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Expanded(child: pw.Text(_lineDescription(line), style: small)),
              pw.SizedBox(width: 12),
              pw.Text(
                formatPaise(line.totalPaise),
                style: small,
                textAlign: pw.TextAlign.right,
              ),
            ],
          ),
        ),
    ],
  );
}

String _lineDescription(BillLine line) {
  final String unit = line.unit.trim();
  final String qty = '${formatQty(line.qty)}${unit.isEmpty ? '' : ' $unit'}';
  return '${line.productName} × $qty';
}

pw.Widget _metaRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(label, style: const pw.TextStyle(fontSize: 9.5)),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(fontSize: 9.5),
          ),
        ),
      ],
    ),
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
  final pw.Font font = await loadGeistFont();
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
