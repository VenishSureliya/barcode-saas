import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../theme/app_theme.dart';
import '../ui/app_dialog.dart';
import '../ui/app_text_field.dart';
import '../ui/wrapping_button.dart';

/// The row just created by the quick-add dialog.
typedef QuickAddedCustomer = ({String id, String name, String? phone});

/// Creates a customer from the checkout without leaving the sale.
///
/// The name is required and the phone is optional. Both labels stay above their
/// boxes, and a failure from the repository is mapped to plain words instead of
/// closing the dialog and losing what was typed.
Future<QuickAddedCustomer?> showQuickAddCustomerDialog(
  BuildContext context, {
  required Future<String> Function(String name, String? phone) create,
}) {
  return showAppDialog<QuickAddedCustomer>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) =>
        PopScope(canPop: false, child: _QuickAddCustomerDialog(create: create)),
  );
}

class _QuickAddCustomerDialog extends StatefulWidget {
  const _QuickAddCustomerDialog({required this.create});

  final Future<String> Function(String name, String? phone) create;

  @override
  State<_QuickAddCustomerDialog> createState() =>
      _QuickAddCustomerDialogState();
}

class _QuickAddCustomerDialogState extends State<_QuickAddCustomerDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  bool _busy = false;
  String? _nameError;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Enter the customer name.');
      _nameFocus.requestFocus();
      return;
    }
    final String phoneText = _phone.text.trim();
    final String? phone = phoneText.isEmpty ? null : phoneText;
    setState(() {
      _busy = true;
      _nameError = null;
      _failure = null;
    });
    try {
      final String id = await widget.create(name, phone);
      if (!mounted) return;
      Navigator.of(context).pop((id: id, name: name, phone: phone));
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = failureMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return AppDialog(
      title: Semantics(header: true, child: const Text('New customer')),
      description: const Text(
        'Save a customer and keep their udhaar bills in one place.',
      ),
      actions: <Widget>[
        WrappingButton(
          label: 'Cancel',
          variant: AppButtonVariant.outline,
          enabled: !_busy,
          onPressed: () => Navigator.of(context).pop(),
        ),
        WrappingButton(
          label: _busy ? 'Adding…' : 'Add customer',
          enabled: !_busy,
          onPressed: _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            label: 'Name (required)',
            semanticsLabel: 'Name',
            controller: _name,
            focusNode: _nameFocus,
            autofocus: true,
            enabled: !_busy,
            error: _nameError,
            placeholder: 'e.g. Ramesh Kumar',
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            onSubmitted: (_) => _phoneFocus.requestFocus(),
          ),
          const SizedBox(height: Space.lg),
          AppTextField(
            label: 'Phone (optional)',
            semanticsLabel: 'Phone',
            controller: _phone,
            focusNode: _phoneFocus,
            enabled: !_busy,
            placeholder: 'e.g. 9876543210',
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
          ),
          if (_failure case final String failure) ...<Widget>[
            const SizedBox(height: Space.md),
            Semantics(
              liveRegion: true,
              child: Text(
                failure,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
