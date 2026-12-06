import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'pull_to_refresh.dart';

/// The frame every screen page shares: one scroll view, one width cap, one
/// heading, and any actions beside it.
///
/// The heading is drawn once here rather than in each screen, so the title
/// scale, the gap under it and the page margin cannot drift between sections.
/// The content always starts at the top of the window: a page that is short is
/// a short page, not a page floating in the middle.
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

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 900;

        final Widget heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (leading case final Widget widget) ...<Widget>[
              widget,
              const SizedBox(height: Space.md),
            ],
            if (eyebrow case final String text) ...<Widget>[
              Text(text, style: theme.eyebrow),
              const SizedBox(height: Space.sm),
            ],
            Semantics(header: true, child: Text(title, style: theme.pageTitle)),
            if (subtitle case final String text) ...<Widget>[
              const SizedBox(height: Space.xs + 2),
              Text(text, style: theme.muted),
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
            wide ? 32 : Space.lg,
            wide ? 28 : Space.lg,
            wide ? 32 : Space.lg,
            48,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (actions.isEmpty)
                    heading
                  else if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Expanded(child: heading),
                        const SizedBox(width: Space.lg),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (
                              int i = 0;
                              i < actions.length;
                              i++
                            ) ...<Widget>[
                              if (i > 0) const SizedBox(width: Space.sm),
                              actions[i],
                            ],
                          ],
                        ),
                      ],
                    )
                  else ...<Widget>[
                    heading,
                    const SizedBox(height: Space.lg),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: actions,
                    ),
                  ],
                  const SizedBox(height: Space.xl),
                  ...children,
                ],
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
