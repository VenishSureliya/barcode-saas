import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';
import 'barcode_scanner_page.dart';

/// A text field and a camera button, together.
///
/// A barcode is either typed from the label or read from the package. Keeping
/// the two in one control means every screen that links a barcode - the product
/// form today - gets the same layout, the same 48 px target and the same
/// camera permission behaviour instead of re-inventing them.
class BarcodeField extends StatelessWidget {
  const BarcodeField({
    required this.controller,
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: FieldSemantics(
            label: 'Barcode',
            child: ShadInput(
              controller: controller,
              placeholder: const Text('Barcode (optional)'),
              enabled: enabled,
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        BarcodeScanButton(
          enabled: enabled,
          onScanned: (String code) => controller.text = code,
        ),
      ],
    );
  }
}

/// Opens the camera and hands back the first barcode it reads.
class BarcodeScanButton extends StatelessWidget {
  const BarcodeScanButton({
    required this.onScanned,
    this.enabled = true,
    super.key,
  });

  final ValueChanged<String> onScanned;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Scan a barcode with the camera',
      child: ShadButton.outline(
        height: 48,
        leading: const Icon(LucideIcons.scanBarcode, size: 15),
        onPressed: enabled
            ? () async {
                final String? code = await showBarcodeScanner(context);
                if (code != null && code.isNotEmpty) onScanned(code);
              }
            : null,
        child: const ButtonLabel('Scan'),
      ),
    );
  }
}
