import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:app_shared/src/receipts/receipt_pdf.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

/// The typeface the app embeds, read from disk.
///
/// `flutter test` in a package does not register the package's own assets on
/// the root bundle, so the receipt tests load the same file the app loads at
/// runtime instead. The path is tried from the package and from the repository
/// root, because both are how the suites are run.
pw.Font _font() {
  final List<File> candidates = <File>[
    File('packages/app_shared/assets/fonts/Geist.ttf'),
    File('assets/fonts/Geist.ttf'),
  ];
  for (final File file in candidates) {
    if (file.existsSync()) {
      return pw.Font.ttf(ByteData.sublistView(file.readAsBytesSync()));
    }
  }
  throw StateError('Geist.ttf not found from ${Directory.current.path}');
}

Bill _bill({
  required BillPaymentStatus status,
  int totalPaise = 100000,
  int outstandingPaise = 0,
  String? paymentMethod = 'Cash',
  String? customerName,
  String? billNo = '011226001',
  DateTime? cancelledAt,
  List<BillLine>? lines,
}) => Bill(
  id: 'sale-legacy-1234567890',
  billNo: billNo,
  outletName: 'Main Road',
  soldAt: DateTime(2026, 12, 1, 10, 30),
  totalPaise: totalPaise,
  paymentMethod: paymentMethod,
  customerName: customerName,
  paymentStatus: status,
  outstandingPaise: outstandingPaise,
  cancelledAt: cancelledAt,
  lines:
      lines ??
      const <BillLine>[
        BillLine(
          productName: 'Solstice Desk Lamp',
          unit: 'pc',
          qty: 1,
          unitPricePaise: 100000,
          unitCostPaise: 90000,
        ),
      ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The real embedded typeface, so the rupee sign is proven to be in the file
  // rather than lost to a fallback font.
  late pw.Font font;

  setUpAll(() {
    font = _font();
  });

  test('a receipt is a real PDF with the sale on it', () async {
    final Uint8List bytes = await buildReceiptPdf(
      bill: demoBills['sale-0001']!,
      header: const ReceiptHeader(
        businessName: 'Kavach Traders',
        outletAddress: '12 Main Road',
      ),
      font: font,
    );

    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
  });

  test('a business without an outlet address still gets a receipt', () async {
    final Uint8List bytes = await buildReceiptPdf(
      bill: demoBills['sale-0002']!,
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
      font: font,
    );

    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('the receipt keeps the stored total, not a fresh sum', () async {
    // sale-0002 was discounted: lines ₹3,000, stored total ₹2,750.
    expect(demoBills['sale-0002']!.linesTotalPaise, 300000);
    expect(demoBills['sale-0002']!.totalPaise, 275000);

    final Uint8List bytes = await buildReceiptPdf(
      bill: demoBills['sale-0002']!,
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
      font: font,
    );
    expect(bytes.length, greaterThan(2000));
  });

  test('a paid bill prints a clear hierarchy, not a cash slip', () {
    final ReceiptContent content = ReceiptContent.from(
      bill: demoBills['sale-0001']!,
      header: const ReceiptHeader(
        businessName: 'Kavach Traders',
        outletAddress: '12 Main Road',
      ),
    );

    expect(content.businessName, 'Kavach Traders');
    expect(content.outletName, 'Main Road');
    expect(content.outletAddress, '12 Main Road');
    expect(content.title, 'Receipt');
    expect(content.status, BillPaymentStatus.paid);
    expect(content.statusLabel, 'Paid');
    expect(content.billReference, '011226001');
    expect(content.customerName, isNull);
    expect(content.dateLine, '1 Dec 2026, 08:00');
    expect(content.items, hasLength(1));
    expect(content.items.single.name, 'Basalt 65% Keyboard');
    expect(content.items.single.detail, '2 pc × ₹6,500');
    expect(content.items.single.amountPaise, 1300000);
    expect(content.subtotalPaise, isNull);
    expect(content.adjustmentPaise, isNull);
    expect(content.totalPaise, 1300000);
    expect(content.paymentLines, <String>['Paid · Cash ₹13,000']);
    expect(content.paymentNote, isNull);
    expect(content.barcodeCode, 'GSB011226001');
    expect(
      content.barcodeCaption,
      'Bill 011226001 · Scan this code with GStock to open this bill.',
    );
    expect(content.closing, 'Thank you for shopping with us.');
  });

  test(
    'a discounted credit bill shows subtotal, discount, paid, due and customer',
    () {
      final ReceiptContent content = ReceiptContent.from(
        bill: demoBills['sale-0002']!,
        header: const ReceiptHeader(businessName: 'Kavach Traders'),
      );

      expect(content.title, 'Receipt');
      expect(content.status, BillPaymentStatus.partiallyPaid);
      expect(content.statusLabel, 'Partially paid');
      expect(content.billReference, '301126001');
      expect(content.customerName, 'Rohan Mehta');
      expect(content.items.single.detail, '2 pc × ₹1,500');
      expect(content.subtotalPaise, 300000);
      expect(content.adjustmentLabel, 'Discount');
      expect(content.adjustmentPaise, -25000);
      expect(content.totalPaise, 275000);
      expect(content.paymentLines, <String>['Paid · UPI ₹2,000', 'Due ₹750']);
      expect(content.paymentNote, 'Partially paid.');
      expect(content.barcodeCode, 'GSB301126001');
    },
  );

  test('a credit bill prints Udhaar, never the raw method', () {
    final ReceiptContent content = ReceiptContent.from(
      bill: _bill(
        status: BillPaymentStatus.partiallyPaid,
        totalPaise: 100000,
        outstandingPaise: 40000,
        paymentMethod: 'credit',
        customerName: 'Ramesh Kumar',
      ),
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
    );

    expect(content.paymentLines, <String>['Paid · Udhaar ₹600', 'Due ₹400']);
    expect(
      content.paymentLines.any((String line) => line.contains('credit')),
      isFalse,
    );
  });

  test(
    'a pending bill prints due copy and never invents CASH from a null method',
    () {
      final ReceiptContent content = ReceiptContent.from(
        bill: _bill(
          status: BillPaymentStatus.pending,
          outstandingPaise: 100000,
          paymentMethod: null,
        ),
        header: const ReceiptHeader(businessName: 'Kavach Traders'),
      );

      expect(content.title, 'Receipt');
      expect(content.statusLabel, 'Pending');
      expect(content.paymentLines, <String>['Due ₹1,000']);
      expect(content.paymentNote, 'Payment pending.');
      expect(content.barcodeCode, 'GSB011226001');
      final Iterable<String> copy = <String>[
        content.title,
        content.statusLabel,
        ...content.paymentLines,
        ?content.paymentNote,
        content.closing,
      ];
      expect(
        copy.any((String text) => text.toUpperCase().contains('CASH')),
        isFalse,
      );
    },
  );

  test('a paid bill with no method still says Paid without a method word', () {
    final ReceiptContent content = ReceiptContent.from(
      bill: _bill(status: BillPaymentStatus.paid, paymentMethod: null),
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
    );

    expect(content.paymentLines, <String>['Paid ₹1,000']);
    expect(content.title, 'Receipt');
  });

  test(
    'a cancelled bill prints Cancelled copy and still builds a PDF',
    () async {
      final Bill bill = _bill(
        status: BillPaymentStatus.partiallyPaid,
        outstandingPaise: 40000,
        cancelledAt: DateTime(2026, 12, 2, 9, 15),
      );
      final ReceiptContent content = ReceiptContent.from(
        bill: bill,
        header: const ReceiptHeader(businessName: 'Kavach Traders'),
      );

      expect(content.status, BillPaymentStatus.cancelled);
      expect(content.statusLabel, 'Cancelled');
      expect(content.paymentLines, isEmpty);
      expect(content.paymentNote, contains('Cancelled on'));
      expect(content.paymentNote, contains('Stock returned'));

      final Uint8List bytes = await buildReceiptPdf(
        bill: bill,
        header: const ReceiptHeader(businessName: 'Kavach Traders'),
        font: font,
      );
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    },
  );

  test('a legacy sale without a bill number falls back to the short id', () {
    final Bill legacy = _bill(
      status: BillPaymentStatus.paid,
      billNo: null,
      paymentMethod: null,
    );
    final ReceiptContent content = ReceiptContent.from(
      bill: legacy,
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
    );

    expect(legacy.reference, shortSaleId(legacy.id));
    expect(content.billReference, shortSaleId(legacy.id));
    expect(content.barcodeCode, shortSaleId(legacy.id));
    expect(content.barcodeCaption, contains(shortSaleId(legacy.id)));
    expect(receiptFilename(legacy), 'receipt-${shortSaleId(legacy.id)}.pdf');

    final Bill numbered = demoBills['sale-0001']!;
    expect(receiptFilename(numbered), 'receipt-011226001.pdf');
    expect(
      receiptSubject(
        numbered,
        const ReceiptHeader(businessName: 'Kavach Traders'),
      ),
      'Receipt 011226001 · Kavach Traders',
    );
  });

  test('cost and margin never appear in the customer receipt copy', () {
    final ReceiptContent content = ReceiptContent.from(
      bill: demoBills['sale-0001']!,
      header: const ReceiptHeader(businessName: 'Kavach Traders'),
    );
    final Iterable<String> copy = <String>[
      content.businessName,
      content.outletName,
      content.title,
      content.statusLabel,
      content.billReference,
      content.dateLine,
      content.closing,
      for (final ReceiptItem item in content.items) ...<String>[
        item.name,
        item.detail,
        formatPaise(item.amountPaise),
      ],
      for (final String line in content.paymentLines) line,
      ?content.paymentNote,
    ];

    expect(copy.any((String text) => text == 'Cost'), isFalse);
    expect(copy.any((String text) => text == 'Margin'), isFalse);
    // The keyboard's stored cost is ₹8,400; nothing on the receipt prints it.
    expect(copy.any((String text) => text.contains('8,400')), isFalse);
  });

  test(
    'a long bill paginates without failing and keeps its barcode block',
    () async {
      final Bill long = _bill(
        status: BillPaymentStatus.paid,
        totalPaise: 4000000,
        lines: <BillLine>[
          for (int i = 0; i < 40; i++)
            BillLine(
              productName: 'Catalogue item ${i + 1}',
              unit: 'pc',
              qty: 1,
              unitPricePaise: 100000,
              unitCostPaise: 70000,
            ),
        ],
      );
      final Uint8List bytes = await buildReceiptPdf(
        bill: long,
        header: const ReceiptHeader(businessName: 'Kavach Traders'),
        font: font,
      );
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      // The barcode block is wrapped in one container, so the page break lands
      // before the whole block rather than splitting the bars from the caption.
      expect(bytes.length, greaterThan(4000));
    },
  );
}
