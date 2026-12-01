import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'skeleton.dart';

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
    this.stackTrailing = false,
    this.tone = PanelTone.plain,
    this.padding = const EdgeInsets.all(20),
    required this.child,
    super.key,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  /// Put the trailing slot under the heading on narrow cards.
  ///
  /// A badge stays beside the title on a phone, but a pair of buttons does not:
  /// sharing the line leaves the heading a 120 px column. Panels with controls
  /// in the trailing slot opt in here; everything else keeps the desktop row.
  final bool stackTrailing;

  final PanelTone tone;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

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
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // A title, its subtitle and a pair of buttons cannot share one line
          // on a phone. Large text always stacks; otherwise only a panel that
          // asked for it does, so a small badge keeps its place beside the
          // title and short panels stay short.
          final bool stacked =
              MediaQuery.textScalerOf(context).scale(14) > 19 ||
              (stackTrailing && constraints.maxWidth < 420);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (stacked) ...<Widget>[
                heading,
                if (trailing case final Widget widget) ...<Widget>[
                  const SizedBox(height: Space.md),
                  Align(alignment: Alignment.centerLeft, child: widget),
                ],
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: heading),
                    if (trailing case final Widget widget) ...<Widget>[
                      const SizedBox(width: Space.md),
                      widget,
                    ],
                  ],
                ),
              const SizedBox(height: Space.lg),
              child,
            ],
          );
        },
      ),
    );
  }
}

/// The same card, with a placeholder where the heading will sit.
///
/// Only for a panel whose title is part of the answer - a count, an outlet
/// name - because a panel with a fixed title uses [AppPanel] and keeps that
/// title while it loads. The eyebrow, when the panel has a fixed one, stays
/// real copy.
class AppPanelSkeleton extends StatelessWidget {
  const AppPanelSkeleton({
    this.eyebrow,
    this.trailing,
    this.showSubtitle = false,
    this.padding = const EdgeInsets.all(20),
    required this.child,
    super.key,
  });

  final String? eyebrow;
  final Widget? trailing;

  /// Reserve the line a subtitle would take, for panels that always have one.
  final bool showSubtitle;

  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ShadCard(
      padding: padding,
      rowMainAxisSize: MainAxisSize.max,
      columnCrossAxisAlignment: CrossAxisAlignment.stretch,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (eyebrow case final String text) ...<Widget>[
                      Text(text, style: theme.eyebrow),
                      const SizedBox(height: Space.xs),
                    ],
                    const SkeletonLine(width: 0.4, height: 16),
                    if (showSubtitle) ...<Widget>[
                      const SizedBox(height: Space.xs),
                      const SkeletonLine(width: 0.65, height: 9),
                    ],
                  ],
                ),
              ),
              if (trailing case final Widget widget) ...<Widget>[
                const SizedBox(width: Space.md),
                widget,
              ],
            ],
          ),
          const SizedBox(height: Space.lg),
          child,
        ],
      ),
    );
  }
}
