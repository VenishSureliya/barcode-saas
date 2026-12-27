import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../inventory/product_barcode.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import 'bill_scan_code.dart';

/// The scannable bill code on the in-app bill page.
///
/// It prints the same code as the receipt PDF, names the human-readable bill
/// reference, and offers a one-tap copy so a customer can be sent the number
/// even when they are not looking at the screen.
class BillBarcodeBlock extends StatelessWidget {
  const BillBarcodeBlock({
    required this.saleId,
    required this.billNo,
    required this.reference,
    super.key,
  });

  final String saleId;
  final String? billNo;
  final String reference;

  String get code => billScanCode(saleId, billNo);

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: reference));
    if (!context.mounted) return;
    showAppToast(
      context,
      title: 'Bill number copied',
      description: reference,
      tone: AppToastTone.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(child: ProductBarcode(code: code)),
        const SizedBox(height: Space.md),
        Text(
          billBarcodeCaption(reference),
          textAlign: TextAlign.center,
          style: theme.tiny,
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.center,
          child: ShadButton.outline(
            height: AppTheme.controlHeight,
            leading: const Icon(LucideIcons.copy, size: 15),
            onPressed: () => _copy(context),
            child: const ButtonLabel('Copy bill number'),
          ),
        ),
      ],
    );
  }
}
