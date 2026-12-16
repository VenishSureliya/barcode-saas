import 'package:app_shared/src/widgets/inventory/product_prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One preference: whether the form should stop asking about barcodes.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('it starts unset, so the first save still asks', () async {
    expect(await ProductPrefs().autoBarcode(), isFalse);
  });

  test('the choice is remembered for the next product', () async {
    final ProductPrefs prefs = ProductPrefs();
    await prefs.setAutoBarcode(true);

    // A fresh instance, as after a relaunch: the answer is on the device.
    expect(await ProductPrefs().autoBarcode(), isTrue);
  });
}
