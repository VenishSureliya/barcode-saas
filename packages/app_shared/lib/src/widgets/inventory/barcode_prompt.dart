import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_check_row.dart';
import '../ui/app_dialog.dart';
import '../ui/app_surface.dart';
import '../ui/button_label.dart';

/// What the shopkeeper chose to do about a missing barcode.
enum BarcodeAnswer {
  /// Make one in the store's own range.
  generate,

  /// Read the one on the packet.
  scan,
}

/// The answer, plus whether the prompt should stop appearing.
typedef BarcodePromptResult = ({BarcodeAnswer answer, bool always});

/// Asks how a product without a barcode should get one.
///
/// Every product needs a code: without one the till cannot add it with a scan,
/// and a label has nothing to print. The two honest ways out are offered here,
/// in one decision, and the tick lets a shop that always wants a generated code
/// stop being asked.
Future<BarcodePromptResult?> showMissingBarcodePrompt(
  BuildContext context, {
  required String productName,
  bool always = false,
}) {
  return showShadDialog<BarcodePromptResult>(
    context: context,
    builder: (BuildContext context) =>
        _MissingBarcodeDialog(productName: productName, always: always),
  );
}

class _MissingBarcodeDialog extends StatefulWidget {
  const _MissingBarcodeDialog({
    required this.productName,
    required this.always,
  });

  final String productName;
  final bool always;

  @override
  State<_MissingBarcodeDialog> createState() => _MissingBarcodeDialogState();
}

class _MissingBarcodeDialogState extends State<_MissingBarcodeDialog> {
  late bool _always = widget.always;

  void _answer(BarcodeAnswer answer) {
    Navigator.of(context)
        .pop<BarcodePromptResult>((answer: answer, always: _always));
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppDialog(
      title: Semantics(
        header: true,
        child: const Text('This product has no barcode'),
      ),
      description: const Text(
        'A barcode lets the till add this product with one scan. Create a code '
        'for it now, or scan the packet if it already carries one.',
      ),
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          leading: const Icon(LucideIcons.scanBarcode, size: 15),
          onPressed: () => _answer(BarcodeAnswer.scan),
          child: const ButtonLabel('Scan the packet'),
        ),
        ShadButton(
          height: 48,
          leading: const Icon(LucideIcons.tag, size: 15),
          onPressed: () => _answer(BarcodeAnswer.generate),
          child: const ButtonLabel('Create a barcode'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.sm,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  LucideIcons.package,
                  size: 16,
                  color: theme.colorScheme.mutedForeground,
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    widget.productName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyStrong,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          AppCheckRow(
            value: _always,
            onChanged: (bool value) => setState(() => _always = value),
            label: 'Always create a code for me',
            hint: 'The form stops asking when the barcode is empty.',
          ),
        ],
      ),
    );
  }
}
