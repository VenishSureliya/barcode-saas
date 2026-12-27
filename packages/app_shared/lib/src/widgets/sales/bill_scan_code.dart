import 'package:app_core/app_core.dart';

/// The code a bill's barcode carries: `GSB` followed by the printed bill
/// number, or the short sale id for a legacy sale recorded before bill
/// numbers existed.
///
/// The receipt PDF and the in-app barcode block both read this one function so
/// they can never print different codes for the same bill.
String billScanCode(String id, String? billNo) {
  final String normalised = billNo == null ? '' : normaliseBillNoInput(billNo);
  return normalised.isEmpty ? shortSaleId(id) : saleScanCode(normalised);
}

/// The human-readable caption printed under a bill barcode.
String billBarcodeCaption(String reference) =>
    'Bill $reference · Scan this code with GStock to open this bill.';
