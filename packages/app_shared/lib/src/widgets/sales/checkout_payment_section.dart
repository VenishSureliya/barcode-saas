import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_field.dart';
import '../ui/app_panel.dart';
import '../ui/app_text_field.dart';
import '../ui/choice_chips.dart';

/// Whether the till is recording a paid sale or putting the balance on udhaar.
enum CheckoutMode {
  paid('Paid'),
  udhaar('Udhaar');

  const CheckoutMode(this.label);

  final String label;
}

/// How the customer paid, or how a deposit was received.
enum CheckoutMethod {
  cash('Cash', 'cash'),
  upi('UPI', 'upi'),
  card('Card', 'card');

  const CheckoutMethod(this.label, this.value);

  final String label;

  /// The value stored on the sale row.
  final String value;
}

/// The parsed result of the optional Received now field.
typedef ReceivedAmount = ({int paise, String? error});

/// Reads a rupee amount typed at the counter as paise.
///
/// Blank means a full udhaar sale. Once anything is typed it has to be a valid
/// positive amount below the bill total; an amount equal to the bill belongs in
/// the Paid mode, where the whole sale settles at once.
ReceivedAmount parseReceivedAmount(String raw, int totalPaise) {
  final String text = raw.trim().replaceAll(',', '');
  if (text.isEmpty) return (paise: 0, error: null);
  final RegExpMatch? match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$')
      .firstMatch(text);
  if (match == null) {
    return (paise: 0, error: 'Enter a valid amount.');
  }
  final int rupees = int.parse(match.group(1)!);
  final String fraction = (match.group(2) ?? '').padRight(2, '0');
  final int paise = rupees * 100 + int.parse(fraction);
  if (paise <= 0) {
    return (paise: 0, error: 'Enter an amount greater than zero.');
  }
  if (paise == totalPaise) {
    return (paise: 0, error: 'For the full total, choose Paid.');
  }
  if (paise > totalPaise) {
    return (
      paise: 0,
      error: 'Received now cannot be more than ${formatPaise(totalPaise)}.',
    );
  }
  return (paise: paise, error: null);
}

/// The payment block inside checkout: Paid / Udhaar, the method chips, and the
/// udhaar customer plus optional deposit.
class CheckoutPaymentSection extends StatelessWidget {
  const CheckoutPaymentSection({
    required this.totalPaise,
    required this.mode,
    required this.onModeChanged,
    required this.method,
    required this.onMethodChanged,
    required this.customerPicker,
    required this.customerError,
    required this.receivedController,
    required this.onReceivedChanged,
    required this.receivedError,
    required this.depositPaise,
    required this.receivedMethod,
    required this.onReceivedMethodChanged,
    this.enabled = true,
    super.key,
  });

  final int totalPaise;
  final CheckoutMode mode;
  final ValueChanged<CheckoutMode> onModeChanged;
  final CheckoutMethod method;
  final ValueChanged<CheckoutMethod> onMethodChanged;
  final Widget customerPicker;
  final String? customerError;
  final TextEditingController receivedController;
  final ValueChanged<String> onReceivedChanged;
  final String? receivedError;
  final int depositPaise;
  final CheckoutMethod receivedMethod;
  final ValueChanged<CheckoutMethod> onReceivedMethodChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool partialDeposit =
        depositPaise > 0 && depositPaise < totalPaise && receivedError == null;

    return AppPanel(
      title: 'Payment',
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ChoiceRow<CheckoutMode>(
            values: const <CheckoutMode>[
              CheckoutMode.paid,
              CheckoutMode.udhaar,
            ],
            selected: mode,
            labelOf: (CheckoutMode value) => value.label,
            onChoose: onModeChanged,
            enabled: enabled,
          ),
          const SizedBox(height: Space.lg),
          if (mode == CheckoutMode.paid) ...<Widget>[
            AppField(
              label: 'Payment method',
              child: _ChoiceRow<CheckoutMethod>(
                values: const <CheckoutMethod>[
                  CheckoutMethod.cash,
                  CheckoutMethod.upi,
                  CheckoutMethod.card,
                ],
                selected: method,
                labelOf: (CheckoutMethod value) => value.label,
                onChoose: onMethodChanged,
                enabled: enabled,
                wrap: true,
              ),
            ),
          ] else ...<Widget>[
            customerPicker,
            if (customerError case final String error) ...<Widget>[
              const SizedBox(height: Space.xs),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: theme.body.copyWith(color: theme.dangerText),
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            AppTextField(
              label: 'Received now',
              controller: receivedController,
              enabled: enabled,
              prefix: '₹',
              placeholder: '0',
              hint: 'Leave blank for full udhaar.',
              error: receivedError,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: onReceivedChanged,
            ),
            if (partialDeposit) ...<Widget>[
              const SizedBox(height: Space.md),
              AppField(
                label: 'Received via',
                child: _ChoiceRow<CheckoutMethod>(
                  values: const <CheckoutMethod>[
                    CheckoutMethod.cash,
                    CheckoutMethod.upi,
                    CheckoutMethod.card,
                  ],
                  selected: receivedMethod,
                  labelOf: (CheckoutMethod value) => value.label,
                  onChoose: onReceivedMethodChanged,
                  enabled: enabled,
                  wrap: true,
                ),
              ),
              const SizedBox(height: Space.md),
              Text(
                '${formatPaise(depositPaise)} received · '
                '${formatPaise(totalPaise - depositPaise)} on udhaar',
                style: theme.tiny.copyWith(
                  color: theme.fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// A segmented choice row that stretches at normal text and wraps to its own
/// rows once text reaches 200 %, so no option is ever squeezed or clipped.
class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChoose,
    required this.enabled,
    this.wrap = false,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChoose;
  final bool enabled;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final Widget chips = ChoiceChips<T>(
      values: values,
      selected: selected,
      labelOf: labelOf,
      onChoose: onChoose,
      enabled: enabled,
    );
    if (largeText || wrap) {
      return Align(alignment: Alignment.centerLeft, child: chips);
    }
    return chips;
  }
}
