import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_field.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';
import 'barcode_scanner_page.dart';

/// A named barcode box and a camera button, together.
///
/// A barcode is either typed from the label or read from the package. Keeping
/// the two in one control means every screen that links a barcode gets the same
/// label, the same hint, the same 48 px target and the same camera permission
/// behaviour instead of re-inventing them.
class BarcodeField extends StatelessWidget {
  const BarcodeField({
    required this.controller,
    this.label = 'Barcode',
    this.hint,
    this.placeholder = 'e.g. 8901234567890',
    this.enabled = true,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? placeholder;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AppField(
      label: label,
      hint: hint,
      child: Row(
        children: <Widget>[
          Expanded(
            child: FieldSemantics(
              label: label,
              child: ShadInput(
                controller: controller,
                enabled: enabled,
                placeholder: Text(placeholder ?? ''),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          BarcodeScanButton(
            enabled: enabled,
            onScanned: (String code) => controller.text = code,
          ),
        ],
      ),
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
        height: AppTheme.controlHeight,
        enabled: enabled,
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
