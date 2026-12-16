import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The product form's device preferences.
///
/// Today that is one answer: whether a product without a barcode should simply
/// be given one. It is a preference, not data about the shop, so it lives on
/// the device rather than in the business's rows.
class ProductPrefs {
  static const String autoBarcodeKey = 'gstock.product.auto_barcode.v1';

  /// False when unset - the first product should be asked about, because the
  /// tick only means "stop asking" once someone has read it.
  Future<bool> autoBarcode() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getBool(autoBarcodeKey) ?? false;
    } on Object {
      // A device with no storage is not a reason to refuse a sale or a save;
      // it only means the prompt shows again next time.
      return false;
    }
  }

  Future<void> setAutoBarcode(bool value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(autoBarcodeKey, value);
    } on Object {
      // See [autoBarcode]: losing a preference is harmless.
    }
  }
}

final Provider<ProductPrefs> productPrefsProvider = Provider<ProductPrefs>(
  (Ref ref) => ProductPrefs(),
);
