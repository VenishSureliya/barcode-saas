import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'pull_to_refresh.dart';
import 'reveal.dart';

/// The frame every screen page shares: one scroll view, one width cap, one
/// action row, and a hairline.
///
/// The page's name is not drawn here. It lives in the top bar, which never
/// scrolls away, so a page spends its first pixels on the thing the person came
/// for instead of repeating the title above it. What stays is the row that
/// holds the way back and the page's own actions.
///
/// Every section gets a place in one staggered entrance, which is why a screen
/// only has to list its widgets - the page owns the timing.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.children,
    this.leading,
    this.actions = const <Widget>[],
    this.onRefresh,
    this.gutter = Space.huge,
    this.maxWidth = defaultMaxWidth,
    super.key,
  });

  /// Sits at the start of the action row. A detail page uses it for its back
  /// control; a tab screen leaves it empty.
  final Widget? leading;
  final List<Widget> actions;
  final List<Widget> children;

  /// Space between the page's content and the edge of the window, on a desk.
  ///
  /// Most pages keep the wider default. A form that is left-aligned can pull
  /// its fields closer to the rail, where a person's eye begins.
  final double gutter;

  /// Reloads what this page shows when it is pulled down.
  ///
  /// Only the native app grows the gesture. On the desktop web build a mouse
  /// drag down the page is not a refresh the person asked for, and the browser
  /// already has its own reload.
  final Future<void> Function()? onRefresh;

  /// One page's width cap. The default is unbounded so every page starts at
  /// the same gutter from the rail and ends at the same margin from the window
  /// edge as the dashboard, instead of leaving a wider gap on large monitors.
  static const double defaultMaxWidth = double.infinity;

  /// The content's width cap. Override only for a page that must stay narrower
  /// than the window; ordinary pages keep the shared margins.
  final double maxWidth;

  static const double _railBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= _railBreakpoint;

        final Widget actionsWrap = Wrap(
          alignment: wide ? WrapAlignment.end : WrapAlignment.start,
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: actions,
        );

        // On a phone or a narrow window the actions become one full-width
        // column in the order the page declares them: same width, same height,
        // same gap, no ragged lines of buttons with mixed edge alignment.
        final Widget stackedActions = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.sm,
          children: actions,
        );

        // The way back on the left, the page's actions on the right. On a phone
        // the two stack and both read from the left edge, because a wrapped
        // right-aligned run leaves a stray indent.
        //
        // The actions get the whole remaining width and align themselves to its
        // right edge. A `Spacer` beside a `Flexible` would split that width in
        // half and wrap the buttons long before the page runs out of room.
        final Widget? bar = actions.isEmpty && leading == null
            ? null
            : wide
            ? Row(
                children: <Widget>[
                  if (leading case final Widget widget) widget,
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: actionsWrap,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (leading case final Widget widget)
                    Align(alignment: Alignment.centerLeft, child: widget),
                  if (actions.isNotEmpty) ...<Widget>[
                    if (leading != null) const SizedBox(height: Space.sm),
                    stackedActions,
                  ],
                ],
              );

        // The gesture exists only in the native app, so the web build keeps
        // its ordinary scroll physics. `AlwaysScrollable` is what lets a page
        // shorter than the window be pulled at all: with the default physics
        // an unscrollable page would swallow the drag. The clamping parent is
        // deliberate: the page must not bounce inside the viewport as well as
        // follow the finger, or the two movements would add up.
        final bool refreshable = onRefresh != null && !kIsWeb;

        final Widget page = SingleChildScrollView(
          physics: refreshable
              ? const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                )
              : null,
          padding: EdgeInsets.fromLTRB(
            wide ? gutter : 20,
            wide ? 28 : 16,
            wide ? gutter : 20,
            56,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: RevealGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (bar case final Widget widget) ...<Widget>[
                      widget,
                      // A hairline closes the action row, with a short blue
                      // segment drawing across it: the one decorative mark on a
                      // page.
                      const SizedBox(height: Space.md),
                      SizedBox(
                        height: 2,
                        child: Stack(
                          children: <Widget>[
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: theme.colorScheme.border,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            RuleReveal(
                              width: 64,
                              color: theme.colorScheme.primary,
                              order: 1,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                    ],
                    for (int i = 0; i < children.length; i++)
                      Reveal(
                        order: i + (bar == null ? 1 : 2),
                        child: children[i],
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        if (!refreshable) return page;

        return PullToRefresh(onRefresh: onRefresh!, child: page);
      },
    );
  }
}
