/// The receipt as a document a customer can be handed or sent.
///
/// It is built from the stored sale, never from today's catalogue: prices,
/// costs and the total are the ones that applied when the sale was recorded.
/// The layout is a clear A5 receipt: business and outlet heading, the word
/// `Receipt` with its payment status, bill reference and date, the itemised
/// lines with their quantity and unit price, subtotal/discount when the stored
/// total differs from the line sum, the total as the lead figure, a payment
/// block, and a barcode that opens the bill in GStock. The typeface is embedded
/// in the file, because a receipt that prints in a fallback font - or not at
/// all - is worse than no receipt.
library;

import 'package:app_core/app_core.dart';
import 'package:barcode/barcode.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../pdf/geist_font.dart';
import '../widgets/sales/bill_scan_code.dart';
import '../widgets/sales/bill_status.dart';

/// The business name and, if it has one, the outlet's address.
class ReceiptHeader {
  const ReceiptHeader({required this.businessName, this.outletAddress});

  final String businessName;
  final String? outletAddress;
}

/// One item line as the receipt prints it.
@immutable
class ReceiptItem {
  const ReceiptItem({
    required this.name,
    required this.detail,
    required this.amountPaise,
  });

  /// Product name.
  final String name;

  /// `2 pc × ₹6,500`.
  final String detail;
  final int amountPaise;
}

/// Everything the receipt prints, separated from its PDF layout.
///
/// Tests assert against this model so the customer-facing copy - status,
/// reference, totals, payment block and barcode - can be checked without
/// parsing compressed PDF bytes. Cost and margin have no fields here by
/// design: a customer receipt never prints them.
@immutable
class ReceiptContent {
  const ReceiptContent({
    required this.businessName,
    required this.outletName,
    required this.title,
    required this.status,
    required this.billReference,
    required this.dateLine,
    required this.items,
    required this.totalPaise,
    required this.paymentLines,
    required this.barcodeCode,
    required this.barcodeCaption,
    required this.closing,
    this.outletAddress,
    this.customerName,
    this.subtotalPaise,
    this.adjustmentLabel,
    this.adjustmentPaise,
    this.paymentNote,
  });

  factory ReceiptContent.from({
    required Bill bill,
    required ReceiptHeader header,
  }) {
    final String address = header.outletAddress?.trim() ?? '';
    final BillPaymentStatus status = billStatusOf(
      cancelled: bill.cancelled,
      status: bill.paymentStatus,
    );
    final int adjustment = bill.totalPaise - bill.linesTotalPaise;
    final String? rawMethod = bill.paymentMethod?.trim();
    final String? method = rawMethod == null || rawMethod.isEmpty
        ? null
        : paymentMethodLabel(rawMethod);
    final String? rawCustomer = bill.customerName?.trim();
    final String? customer = rawCustomer == null || rawCustomer.isEmpty
        ? null
        : rawCustomer;

    final int outstanding = status == BillPaymentStatus.cancelled
        ? 0
        : bill.outstandingPaise > 0
        ? bill.outstandingPaise
        : 0;
    final int paid = bill.paidPaise;
    final String methodPart = method == null ? '' : ' · $method';

    final List<String> paymentLines = <String>[];
    String? paymentNote;
    if (status == BillPaymentStatus.cancelled) {
      final DateTime? cancelledAt = bill.cancelledAt;
      paymentNote = cancelledAt == null
          ? 'This sale was cancelled and no payment is due.'
          : 'Cancelled on ${_stamp(cancelledAt)}. Stock returned to the shelf.';
    } else {
      if (paid > 0 || status == BillPaymentStatus.paid) {
        paymentLines.add('Paid$methodPart ${formatPaise(paid)}');
      }
      if (outstanding > 0) {
        paymentLines.add('Due ${formatPaise(outstanding)}');
      }
      paymentNote = switch (status) {
        BillPaymentStatus.pending => 'Payment pending.',
        BillPaymentStatus.partiallyPaid => 'Partially paid.',
        _ => null,
      };
    }

    return ReceiptContent(
      businessName: header.businessName,
      outletName: bill.outletName,
      outletAddress: address.isEmpty ? null : address,
      title: 'Receipt',
      status: status,
      billReference: bill.reference,
      dateLine: _stamp(bill.soldAt),
      customerName: customer,
      items: <ReceiptItem>[
        for (final BillLine line in bill.lines)
          ReceiptItem(
            name: line.productName,
            detail: _lineDetail(line),
            amountPaise: line.totalPaise,
          ),
      ],
      subtotalPaise: adjustment == 0 ? null : bill.linesTotalPaise,
      adjustmentLabel: adjustment == 0
          ? null
          : adjustment < 0
          ? 'Discount'
          : 'Adjustment',
      adjustmentPaise: adjustment == 0 ? null : adjustment,
      totalPaise: bill.totalPaise,
      paymentLines: paymentLines,
      paymentNote: paymentNote,
      barcodeCode: billScanCode(bill.id, bill.billNo),
      barcodeCaption: billBarcodeCaption(bill.reference),
      closing: 'Thank you for shopping with us.',
    );
  }

  final String businessName;
  final String outletName;
  final String? outletAddress;

  /// Always `Receipt`; the payment method is not part of the title.
  final String title;
  final BillPaymentStatus status;

  /// The printed bill number, or the legacy short sale id.
  final String billReference;
  final String dateLine;
  final String? customerName;
  final List<ReceiptItem> items;
  final int? subtotalPaise;
  final String? adjustmentLabel;
  final int? adjustmentPaise;
  final int totalPaise;

  /// Payment lines such as `Paid · Cash ₹13,000` and `Due ₹750`.
  final List<String> paymentLines;

  /// Pending/partial/cancelled copy under the payment lines.
  final String? paymentNote;

  /// `GSB<billNo>`, or the short sale id for a legacy sale without a bill no.
  final String barcodeCode;
  final String barcodeCaption;
  final String closing;

  String get statusLabel => status.label;
}

/// The name the shared receipt file carries, using the bill reference.
String receiptFilename(Bill bill) => 'receipt-${bill.reference}.pdf';

/// The subject shown by the share sheet, using the bill reference.
String receiptSubject(Bill bill, ReceiptHeader header) =>
    'Receipt ${bill.reference} · ${header.businessName}';

/// Builds the PDF bytes for one bill.
///
/// [font] is injectable so a test can build the document without loading an
/// asset; the app always passes [loadGeistFont]'s answer.
Future<Uint8List> buildReceiptPdf({
  required Bill bill,
  required ReceiptHeader header,
  required pw.Font font,
}) async {
  final ReceiptContent content = ReceiptContent.from(
    bill: bill,
    header: header,
  );
  final pw.Document document = pw.Document(
    title: 'Receipt ${bill.reference}',
    author: header.businessName,
    subject: receiptSubject(bill, header),
  );
  final pw.ThemeData theme = pw.ThemeData.withFont(base: font, bold: font);

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.fromLTRB(30, 28, 30, 28),
      theme: theme,
      build: (pw.Context context) => <pw.Widget>[
        _headerBlock(content),
        _metaBlock(content),
        _itemsBlock(content),
        _totalsBlock(content),
        _paymentBlock(content),
        _barcodeBlock(content),
      ],
    ),
  );

  return document.save();
}

pw.Widget _headerBlock(ReceiptContent content) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pw.Text(
        content.businessName,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: 17,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.6,
        ),
      ),
      pw.SizedBox(height: 3),
      pw.Text(
        content.outletName,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 10.5),
      ),
      if (content.outletAddress case final String address) ...<pw.Widget>[
        pw.SizedBox(height: 1),
        pw.Text(
          address,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
        ),
      ],
      pw.SizedBox(height: 12),
      pw.Text(
        content.title,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: 15,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
      pw.SizedBox(height: 3),
      pw.Text(
        content.statusLabel,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
          color: content.status == BillPaymentStatus.cancelled
              ? PdfColor.fromInt(0xFFD61C20)
              : PdfColors.black,
        ),
      ),
    ],
  );
}

pw.Widget _metaBlock(ReceiptContent content) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pw.SizedBox(height: 10),
      _hairline(),
      pw.SizedBox(height: 8),
      _metaRow('Bill no.', content.billReference),
      _metaRow('Date', content.dateLine),
      if (content.customerName case final String customer)
        _metaRow('Customer', customer),
      pw.SizedBox(height: 8),
      _hairline(),
    ],
  );
}

pw.Widget _itemsBlock(ReceiptContent content) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pw.SizedBox(height: 8),
      pw.Row(
        children: <pw.Widget>[
          pw.Expanded(
            child: pw.Text(
              'Item',
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey700,
              ),
            ),
          ),
          pw.Text(
            'Amount',
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey700,
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 2),
      for (final ReceiptItem item in content.items) _itemRow(item),
    ],
  );
}

pw.Widget _itemRow(ReceiptItem item) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text(item.name, style: const pw.TextStyle(fontSize: 10)),
              pw.SizedBox(height: 1),
              pw.Text(
                item.detail,
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Text(
          formatPaise(item.amountPaise),
          textAlign: pw.TextAlign.right,
          style: const pw.TextStyle(fontSize: 10),
        ),
      ],
    ),
  );
}

pw.Widget _totalsBlock(ReceiptContent content) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      if (content.subtotalPaise case final int subtotal)
        _amountRow('Subtotal', formatPaise(subtotal)),
      if (content.adjustmentPaise case final int adjustment)
        _amountRow(
          content.adjustmentLabel ?? 'Adjustment',
          formatPaise(adjustment),
        ),
      pw.SizedBox(height: 4),
      _hairline(),
      pw.SizedBox(height: 6),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: <pw.Widget>[
          pw.Expanded(
            child: pw.Text(
              'Total',
              style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Text(
            formatPaise(content.totalPaise),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    ],
  );
}

pw.Widget _paymentBlock(ReceiptContent content) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: <pw.Widget>[
      pw.SizedBox(height: 10),
      for (final String line in content.paymentLines)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1),
          child: pw.Text(
            line,
            style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold),
          ),
        ),
      if (content.paymentNote case final String note)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 2),
          child: pw.Text(
            note,
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
        ),
    ],
  );
}

pw.Widget _barcodeBlock(ReceiptContent content) {
  // Kept inside one container so a long bill moves the whole barcode and its
  // caption to the next page together instead of orphaning the bars.
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 16),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: <pw.Widget>[
        pw.Center(
          child: pw.BarcodeWidget(
            data: content.barcodeCode,
            barcode: Barcode.code128(),
            width: 210,
            height: 42,
            drawText: false,
            padding: const pw.EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          content.barcodeCode,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 8.5, letterSpacing: 1.1),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          content.barcodeCaption,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 10),
        pw.Text(
          content.closing,
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 10),
        ),
      ],
    ),
  );
}

pw.Widget _hairline() => pw.Divider(
  color: const PdfColor.fromInt(0xFFE4DDD1),
  thickness: 0.6,
  height: 1,
);

pw.Widget _metaRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.SizedBox(
          width: 58,
          child: pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.grey700),
          ),
        ),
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

pw.Widget _amountRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      children: <pw.Widget>[
        pw.Expanded(
          child: pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ),
        pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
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
    filename: receiptFilename(bill),
    subject: receiptSubject(bill, header),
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

String _lineDetail(BillLine line) {
  final String unit = line.unit.trim();
  final String qty = formatQty(line.qty);
  final String qtyUnit = unit.isEmpty ? qty : '$qty $unit';
  return '$qtyUnit × ${formatPaise(line.unitPricePaise)}';
}
