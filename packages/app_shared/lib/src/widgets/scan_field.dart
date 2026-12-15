import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../providers/app_providers.dart';
import 'ui/field_semantics.dart';

/// The field a till needs: type to search, or let a scan gun type for you.
///
/// A gun is a keyboard. It types into whatever has focus and ends the code with
/// Enter, so a till with a separate scan box and a separate search box has two
/// controls fighting for one focus. They are the same field here: the burst
/// lands where the counter can see it, Enter hands the code to the one scan
/// pipeline, and the same characters filter the list while they arrive.
///
/// [KeyboardWedgeParser] covers the guns that are configured to send no
/// terminator at all: reaching the parser's length flushes the code, so those
/// still complete without an Enter. A code is only ever reported to the page
/// that mounted this field — there is no global key filter — so a scan cannot
/// land in a field somewhere else, which is how the reference did it.
class ScanField extends ConsumerStatefulWidget {
  const ScanField({
    required this.controller,
    this.onChanged,
    this.placeholder = const Text('Scan a barcode or search'),
    this.label = 'Scan a barcode or search',
    this.enabled = true,
    this.autofocus = false,
    super.key,
  });

  /// Owned by the page, because the page keeps the text while it filters.
  final TextEditingController controller;

  /// Called with every edit, so the page can filter as a person types.
  final ValueChanged<String>? onChanged;

  final Widget placeholder;

  /// What a screen reader announces. The field has no visible label: it is the
  /// first row of the panel it sits in.
  final String label;

  final bool enabled;

  /// True where the counter should be able to shoot without tapping first.
  final bool autofocus;

  @override
  ConsumerState<ScanField> createState() => _ScanFieldState();
}

class _ScanFieldState extends ConsumerState<ScanField> {
  final KeyboardWedgeParser _parser = KeyboardWedgeParser();

  /// How much of the field's text the parser has already been fed, so an edit
  /// that only appends sends only the new characters.
  int _fed = 0;

  @override
  void dispose() {
    _parser.reset();
    super.dispose();
  }

  /// Hands a completed code to the one scan pipeline, then clears the field so
  /// the next scan starts from nothing.
  void _report(String value) {
    _parser.reset();
    _fed = 0;
    ref.read(scanServiceProvider).reportGunScan(value);
    widget.controller.clear();
  }

  void _submit(String raw) {
    final String value = normaliseBarcode(raw);
    if (value.isEmpty) return;
    // A person's Enter on a search — "desk lamp" — is not a code. Every
    // symbology the camera or a gun reads is one unbroken token, so text with
    // a space in it stays a filter and is never looked up as a barcode.
    if (value.contains(' ') || value.contains('\t')) return;
    _report(value);
  }

  void _typed(String text) {
    // A delete or a paste leaves the buffer describing text that is no longer
    // there, so the parser starts again from what the field now holds.
    if (text.length < _fed) {
      _parser.reset();
      _fed = 0;
    }
    final String added = text.substring(_fed);
    _fed = text.length;

    // A code is ASCII; splitting on code units is enough to feed the parser.
    for (final String character in added.split('')) {
      if (_parser.feed(character) case final String code) {
        // A length flush, not an Enter: a gun that sends no terminator.
        _report(normaliseBarcode(code));
        return;
      }
    }
    widget.onChanged?.call(text);
  }

  @override
  Widget build(BuildContext context) {
    return FieldSemantics(
      label: widget.label,
      child: ShadInput(
        controller: widget.controller,
        enabled: widget.enabled,
        autofocus: widget.autofocus,
        leading: const Icon(LucideIcons.search, size: 15),
        // The label above is the field's name; the placeholder is the same
        // words drawn for a sighted reader, so it is not spoken twice.
        placeholder: ExcludeSemantics(child: widget.placeholder),
        onChanged: _typed,
        // A gun's Enter and a person's Enter are the same key, and at a till
        // they mean the same thing: the text in the box is a code to look up.
        onSubmitted: _submit,
      ),
    );
  }
}
