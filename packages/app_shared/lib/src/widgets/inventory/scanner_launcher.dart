import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'barcode_scanner_page.dart';

/// Reads one barcode with the camera and returns it, or null if the person
/// closed the scanner.
typedef BarcodeScanner = Future<String?> Function(BuildContext context);

/// The camera scanner every scan control opens.
///
/// The shipped app opens [BarcodeScannerPage]; tests override this one seam so
/// a scan can resolve with a chosen code without a camera on the test machine.
final Provider<BarcodeScanner> barcodeScannerProvider =
    Provider<BarcodeScanner>((Ref ref) => showBarcodeScanner);
