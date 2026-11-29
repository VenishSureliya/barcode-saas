import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// Card chrome shared by the dashboard and the onboarding forms.
///
/// One panel means one padding, one title scale and one gap between header and
/// content, instead of three near-copies that drift apart.
class AppPanel extends StatelessWidget {
  const AppPanel({
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(20),
    required this.child,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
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
        Semantics(header: true, child: Text(title, style: theme.cardTitle)),
        if (subtitle case final String text) ...<Widget>[
          const SizedBox(height: 2),
          Text(text, style: theme.tiny),
        ],
      ],
    );

    return ShadCard(
      padding: padding,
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
