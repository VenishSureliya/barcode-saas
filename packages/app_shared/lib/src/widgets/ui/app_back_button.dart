import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'button_label.dart';

/// Returns from a pushed page.
///
/// A full page covers the tab bar, so the platform back gesture is the only
/// way out on a phone unless the page draws its own control. This is that
/// control, and it is also the desktop answer: a browser history button is not
/// where a mouse user looks for "back" inside the app.
class AppBackButton extends StatelessWidget {
  const AppBackButton({this.label = 'Back', super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ShadButton.ghost(
        height: 48,
        leading: const Icon(LucideIcons.arrowLeft, size: 15),
        onPressed: () => Navigator.maybePop(context),
        child: ButtonLabel(label),
      ),
    );
  }
}
