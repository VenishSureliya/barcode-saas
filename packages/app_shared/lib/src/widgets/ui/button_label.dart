import 'package:flutter/widgets.dart';

/// A button label that shrinks instead of overflowing.
///
/// At 200 % text scaling a label such as "Last 12 weeks" is wider than a phone
/// button. The label is a loose [Flexible] so the button's row gives it the
/// width that is actually left, and a [FittedBox] scales only when that width
/// is not enough. At normal scale the text keeps its size.
class ButtonLabel extends StatelessWidget {
  const ButtonLabel(this.text, {this.maxLines = 1, super.key});

  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      fit: FlexFit.loose,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Text(text, maxLines: maxLines, softWrap: false),
      ),
    );
  }
}
