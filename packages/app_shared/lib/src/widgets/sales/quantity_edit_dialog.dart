import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_dialog.dart';
import '../ui/app_text_field.dart';
import '../ui/wrapping_button.dart';

/// Asks for an exact quantity for one basket line.
///
/// Tapping the quantity in [SaleQuantityStepper] opens this small form so a
/// shopkeeper can sell 1.5 kg or 12.5 m without pressing plus ten times. Counted
/// units such as `pc` still reject a fraction. Returns the accepted positive
/// quantity, or null when the dialog was cancelled.
Future<double?> showQuantityDialog(
  BuildContext context, {
  required String productName,
  required String unit,
  required double initialQuantity,
}) {
  return showAppDialog<double>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) => PopScope(
      canPop: false,
      child: _QuantityDialog(
        productName: productName,
        unit: unit,
        initialQuantity: initialQuantity,
      ),
    ),
  );
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.productName,
    required this.unit,
    required this.initialQuantity,
  });

  final String productName;
  final String unit;
  final double initialQuantity;

  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final TextEditingController _quantity = TextEditingController(
    text: formatQty(widget.initialQuantity),
  );
  final FocusNode _focus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final String raw = _quantity.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Enter a quantity.');
      _focus.requestFocus();
      return;
    }
    final double? parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) {
      setState(() => _error = 'Enter a valid number.');
      _focus.requestFocus();
      return;
    }
    if (parsed <= 0) {
      setState(() => _error = 'Enter a quantity greater than zero.');
      _focus.requestFocus();
      return;
    }
    if (!quantityAllowsFraction(widget.unit) &&
        parsed != parsed.roundToDouble()) {
      setState(() => _error = 'Enter a whole number of ${widget.unit}.');
      _focus.requestFocus();
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool fractional = quantityAllowsFraction(widget.unit);
    return AppDialog(
      title: Semantics(header: true, child: const Text('Edit quantity')),
      description: Text(widget.productName),
      actions: <Widget>[
        WrappingButton(
          label: 'Cancel',
          variant: AppButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
        ),
        WrappingButton(label: 'Set quantity', onPressed: _submit),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            label: 'Quantity (${widget.unit})',
            controller: _quantity,
            focusNode: _focus,
            autofocus: true,
            error: _error,
            hint: fractional
                ? 'Decimals are allowed, for example 1.5 ${widget.unit}.'
                : 'Use a whole number of ${widget.unit}.',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: Space.md),
          Text(
            'Currently ${formatQty(widget.initialQuantity)} ${widget.unit} '
            'in the basket.',
            style: theme.tiny,
          ),
        ],
      ),
    );
  }
}
