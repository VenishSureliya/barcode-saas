import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// How much attention a panel should take.
enum PanelTone {
  /// The default: a white card on the off-white page.
  plain,

  /// A faint blue wash. One per screen at most, for the panel that leads it.
  wash,
}

/// Card chrome shared by the dashboard and the onboarding forms.
///
/// One panel means one padding, one title scale and one gap between header and
/// content, instead of three near-copies that drift apart. The optional
/// [eyebrow] carries the period or status above the title, which is where the
/// page states its scope instead of repeating it in every row.
class AppPanel extends StatelessWidget {
  const AppPanel({
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
    this.tone = PanelTone.plain,
    this.padding = const EdgeInsets.all(20),
    required this.child,
    super.key,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;
  final PanelTone tone;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    // At 200 % text a title and a wide badge cannot share one line on a phone,
    // so the trailing slot moves under the title instead of squeezing it.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (eyebrow case final String text) ...<Widget>[
          Text(text, style: theme.eyebrow),
          const SizedBox(height: Space.xs),
        ],
        Semantics(header: true, child: Text(title, style: theme.cardTitle)),
        if (subtitle case final String text) ...<Widget>[
          const SizedBox(height: 2),
          Text(text, style: theme.tiny),
        ],
      ],
    );

    return ShadCard(
      padding: padding,
      backgroundColor: tone == PanelTone.wash ? theme.wash : null,
      rowMainAxisSize: MainAxisSize.max,
      columnCrossAxisAlignment: CrossAxisAlignment.stretch,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (stacked) ...<Widget>[
            heading,
            if (trailing case final Widget widget) ...<Widget>[
              const SizedBox(height: Space.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: widget,
                ),
              ),
            ],
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: heading),
                ?trailing,
              ],
            ),
          const SizedBox(height: Space.lg),
          child,
        ],
      ),
    );
  }
}
