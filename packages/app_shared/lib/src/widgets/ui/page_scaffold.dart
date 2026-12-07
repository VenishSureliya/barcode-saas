import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'pull_to_refresh.dart';
import 'reveal.dart';

/// The frame every screen page shares: one scroll view, one width cap, one
/// heading, and any actions beside it.
///
/// The heading is drawn once here rather than in each screen, so the title
/// scale, the gap under it and the page margin cannot drift between sections.
/// The content always starts at the top of the window: a page that is short is
/// a short page, not a page floating in the middle.
///
/// Every section gets a place in one staggered entrance, which is why a screen
/// only has to list its widgets - the page owns the timing.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    this.eyebrow,
    this.leading,
    this.actions = const <Widget>[],
    this.onRefresh,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;

  /// Sits above the heading. A product page uses it for its back control; a
  /// tab screen leaves it empty.
  final Widget? leading;
  final List<Widget> actions;
  final List<Widget> children;

  /// Reloads what this page shows when it is pulled down.
  ///
  /// Only the native app grows the gesture. On the desktop web build a mouse
  /// drag down the page is not a refresh the person asked for, and the browser
  /// already has its own reload.
  final Future<void> Function()? onRefresh;

  /// Wide enough for a seven-column table, narrow enough that a line of prose
  /// stays readable on a large monitor.
  static const double maxWidth = 1280;

  static const double _railBreakpoint = 900;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= _railBreakpoint;

        final Widget heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (leading case final Widget widget) ...<Widget>[
              widget,
              const SizedBox(height: Space.md),
            ],
            if (eyebrow case final String text) ...<Widget>[
              ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    RuleReveal(
                      width: 18,
                      color: theme.colorScheme.primary,
                      thickness: 2,
                    ),
                    const SizedBox(width: Space.sm),
                    Flexible(child: Text(text, style: theme.eyebrow)),
                  ],
                ),
              ),
              const SizedBox(height: Space.sm),
            ],
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.pageTitle.copyWith(
                  fontSize: wide ? 38 : 31,
                  height: 1.08,
                ),
              ),
            ),
            if (subtitle case final String text) ...<Widget>[
              const SizedBox(height: Space.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(text, style: theme.muted),
              ),
            ],
          ],
        );

        final Widget actionsRow = actions.isEmpty
            ? const SizedBox.shrink()
            : Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: actions,
              );

        // Under the heading on a phone the buttons are a left-aligned block.
        // Ending a shorter second run at the right edge of the longest one (the
        // Wrap's own width) leaves a stray indent when three actions wrap.
        final Widget actionsStart = actions.isEmpty
            ? const SizedBox.shrink()
            : Wrap(
                alignment: WrapAlignment.start,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: actions,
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
            wide ? 40 : 20,
            wide ? 36 : 20,
            wide ? 40 : 20,
            56,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxWidth),
              child: RevealGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (wide && actions.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: <Widget>[
                          Expanded(child: heading),
                          const SizedBox(width: Space.xl),
                          Flexible(child: actionsRow),
                        ],
                      )
                    else ...<Widget>[
                      heading,
                      if (actions.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.lg),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: actionsStart,
                        ),
                      ],
                    ],
                    const SizedBox(height: Space.lg),
                    // A hairline closes the heading, with a short blue segment
                    // drawing across it: the one decorative mark on a page.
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
                    const SizedBox(height: Space.xxl),
                    for (int i = 0; i < children.length; i++)
                      Reveal(order: i + 2, child: children[i]),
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
