import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_dialog.dart';
import 'app_field.dart';
import 'button_label.dart';
import 'field_semantics.dart';

/// The word someone typed, and whether they asked to take it further.
typedef WordPromptResult = ({String word, bool configure});

/// Asks for one word: a new category, a unit the list does not have.
///
/// A category and a unit are both just a word the catalogue will now use, so
/// one dialog serves both. The label is written above the box and the hint
/// gives an example, because "Category" on its own leaves a shopkeeper holding
/// a keyboard and no idea what belongs there.
Future<WordPromptResult?> showWordPrompt(
  BuildContext context, {
  required String title,
  required String label,
  required String confirmLabel,
  String? hint,
  String? placeholder,
  bool offerConfigure = false,
}) {
  return showShadDialog<WordPromptResult>(
    context: context,
    builder: (BuildContext context) => _WordPrompt(
      title: title,
      label: label,
      confirmLabel: confirmLabel,
      hint: hint,
      placeholder: placeholder,
      offerConfigure: offerConfigure,
    ),
  );
}

class _WordPrompt extends StatefulWidget {
  const _WordPrompt({
    required this.title,
    required this.label,
    required this.confirmLabel,
    this.hint,
    this.placeholder,
    this.offerConfigure = false,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String? hint;
  final String? placeholder;
  final bool offerConfigure;

  @override
  State<_WordPrompt> createState() => _WordPromptState();
}

class _WordPromptState extends State<_WordPrompt> {
  final TextEditingController _word = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  void _submit({required bool configure}) {
    final String word = _word.text.trim();
    if (word.isEmpty) {
      setState(() => _error = 'Enter a name first.');
      return;
    }
    Navigator.of(context)
        .pop<WordPromptResult>((word: word, configure: configure));
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppDialog(
      title: Semantics(header: true, child: Text(widget.title)),
      actions: <Widget>[
        if (widget.offerConfigure)
          ShadButton.outline(
            height: 48,
            onPressed: () => _submit(configure: true),
            child: const ButtonLabel('Add and configure'),
          ),
        ShadButton(
          height: 48,
          onPressed: () => _submit(configure: false),
          child: ButtonLabel(widget.confirmLabel),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppField(
            label: widget.label,
            hint: widget.hint,
            child: FieldSemantics(
              label: widget.label,
              child: ShadInput(
                controller: _word,
                autofocus: true,
                placeholder: Text(widget.placeholder ?? 'Type the name'),
                onSubmitted: (_) => _submit(configure: false),
              ),
            ),
          ),
          if (_error case final String error) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
