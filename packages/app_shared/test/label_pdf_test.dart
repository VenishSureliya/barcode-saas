import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:app_shared/src/labels/label_sheets.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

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

Product _product(int index) => Product(
  id: 'p$index',
  businessId: demoBusinessId,
  name: 'Item ${index.toString().padLeft(2, '0')}',
  unit: 'pc',
  barcode: 'LABEL${index.toString().padLeft(3, '0')}',
  costPaise: 100000,
  pricePaise: 150000,
  reorderPoint: 2,
  active: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late pw.Font font;

  setUpAll(() {
    font = _font();
  });

  test('a label sheet is a real PDF with a page per sheet', () async {
    final List<Product> products = <Product>[
      for (int i = 0; i < 25; i++) _product(i),
    ];
    final LabelPlan plan = planLabels(
      products: products,
      stockedProductIds: products.map((Product p) => p.id).toSet(),
    );

    final Uint8List bytes = await buildLabelPdf(
      plan: plan,
      font: font,
      businessName: 'Sureliya Traders',
    );

    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
    // Two sheets were written, plus the page tree that holds them.
    final String raw = latin1.decode(bytes);
    expect('/Type/Page'.allMatches(raw).length, 3);
    expect(raw, contains('/Count 2'));
  });

  test('an empty plan is refused rather than exporting a blank file', () {
    final LabelPlan empty = planLabels(
      products: const <Product>[],
      stockedProductIds: const <String>{},
    );

    expect(() => buildLabelPdf(plan: empty, font: font), throwsArgumentError);
  });
}
