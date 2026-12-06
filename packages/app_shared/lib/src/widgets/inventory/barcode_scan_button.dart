import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_dialog.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';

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

/// Shows the camera in a dialog and resolves with the scanned value.
Future<String?> showBarcodeScanner(BuildContext context) {
  return showShadDialog<String>(
    context: context,
    builder: (BuildContext context) => const _BarcodeScannerDialog(),
  );
}

class _BarcodeScannerDialog extends StatefulWidget {
  const _BarcodeScannerDialog();

  @override
  State<_BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<_BarcodeScannerDialog> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _handled = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      _handled = true;
      Navigator.of(context).pop(raw);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: Semantics(header: true, child: const Text('Scan a barcode')),
      description: const Text(
        'Point the camera at the barcode on the package. It fills the box for '
        'you, and you can still type it instead.',
      ),
      maxWidth: 380,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
      ],
      child: SizedBox(
        height: 260,
        child: MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (BuildContext context, MobileScannerException error) {
            final ShadThemeData theme = ShadTheme.of(context);
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      LucideIcons.cameraOff,
                      size: 24,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      'The camera could not start. Type the barcode '
                      'instead.',
                      textAlign: TextAlign.center,
                      style: theme.muted,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
