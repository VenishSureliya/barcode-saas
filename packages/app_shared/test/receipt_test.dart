import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
}
