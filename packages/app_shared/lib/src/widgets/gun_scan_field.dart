import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import 'ui/field_semantics.dart';

/// Captures keyboard-wedge scanner input.
///
/// A USB/Bluetooth gun types the code and presses Enter, which arrives through
/// `onSubmitted` exactly like typed text. Autofocus keeps it ready so nobody
/// has to tap the field first. The camera path does **not** use this widget.
class GunScanField extends ConsumerStatefulWidget {
  const GunScanField({this.label = 'Scan input', this.helperText, super.key});

  final String label;
  final String? helperText;

  @override
  ConsumerState<GunScanField> createState() => _GunScanFieldState();
}

class _GunScanFieldState extends ConsumerState<GunScanField> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    if (raw.trim().isEmpty) {
      return;
    }
    ref.read(scanServiceProvider).reportGunScan(raw);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExcludeSemantics(
          child: Text(widget.label, style: theme.textTheme.small),
        ),
        const SizedBox(height: Space.sm),
        FieldSemantics(
          label: widget.label,
          child: ShadInput(
            controller: _controller,
            autofocus: true,
            placeholder: const Text('Scan or type a code, then press Enter'),
            onSubmitted: _submit,
          ),
        ),
        if (widget.helperText case final String helper) ...<Widget>[
          const SizedBox(height: Space.xs),
          Text(helper, style: theme.textTheme.muted),
        ],
      ],
    );
  }
}
