import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';
import '../theme/astryx_tokens.dart';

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
    final ThemeData theme = Theme.of(context);
    final AstryxColors colors = theme.brightness == Brightness.dark
        ? Astryx.dark
        : Astryx.light;
    final BorderRadius radius = BorderRadius.circular(Astryx.radiusElement);

    return TextField(
      controller: _controller,
      autofocus: true,
      textInputAction: TextInputAction.done,
      onSubmitted: _submit,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        filled: true,
        fillColor: colors.backgroundSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Astryx.space3,
          vertical: Astryx.space3,
        ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.borderEmphasized),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
      ),
    );
  }
}
