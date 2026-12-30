import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'page_action.dart';
import 'pull_to_refresh.dart';
import 'reveal.dart';

/// Reports how much of the page bottom is covered by the floating cart strip.
///
/// The shell wraps the routed page in this inherited widget so a page never has
/// to guess whether the strip is showing, how tall it is at the current text
/// scale, or whether the current route is the Cart page (where the strip is
/// hidden because the page itself is the basket). [PageScaffold] adds this to
/// its own bottom breathing room so the last field or action can always scroll
/// clear of the strip.
class CartStripInset extends InheritedWidget {
  const CartStripInset({required this.height, required super.child, super.key});

  /// Total bottom space the strip occupies, including its gap and keyboard
  /// lift. Zero when no strip is visible.
  final double height;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CartStripInset>()?.height ?? 0;

  @override
  bool updateShouldNotify(CartStripInset oldWidget) =>
      height != oldWidget.height;
}

/// The frame every screen page shares: one scroll view, one width cap, one
/// page-action row, one filter area, and a hairline on a desk.
///
/// The page's name is not drawn here. It lives in the top bar, which never
/// scrolls away, so a page spends its first pixels on the thing the person came
/// for instead of repeating the title above it.
///
/// On a phone the Back link and the desk hairline are dropped: the top bar
/// names the page and the platform's back gesture already returns. Only true
/// page actions appear there, as a wrapping row of labelled 48 px buttons.
/// Filters and sorts sit below it as quiet tabs; on a desk a page can ask for
/// its filters to close the same row as its actions.
///
/// Every section gets a place in one staggered entrance, which is why a screen
/// only has to list its widgets - the page owns the timing.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.children,
    this.leading,
    this.actions = const <Widget>[],
    this.filters = const <Widget>[],
    this.inlineFilters = false,
    this.onRefresh,
    this.gutter = Space.huge,
    this.maxWidth = defaultMaxWidth,
    super.key,
  });

  /// Sits at the start of the action row on a desk. A detail page uses it for
  /// its back control; on a phone the row is hidden and the system back
  /// gesture takes its place.
  final Widget? leading;

  /// The page's own actions: create, export, refresh and the like. On a phone
  /// they become labelled compact buttons in one wrapping row; filters never
  /// belong here.
  final List<Widget> actions;

  /// Choice strips such as a period, outlet or direction. They render below
  /// the actions in a tab-like style, separate from buttons.
  final List<Widget> filters;

  /// On a desk, place the filters on the same row as the actions: the page's
  /// buttons stay on the left and the filter strip closes the right edge.
  /// Phones keep the actions row and the full-width filter strip stacked.
  final bool inlineFilters;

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
    final double cartInset = CartStripInset.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= _railBreakpoint;

        final Widget actionsWrap = Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: actions,
        );

        final bool inlineWide = wide && inlineFilters && filters.isNotEmpty;
        final Widget rule = SizedBox(
          height: 1,
          child: ColoredBox(color: theme.colorScheme.border),
        );
        final List<Widget> top = <Widget>[];

        if (inlineWide) {
          final Widget actionsLeft = Wrap(
            alignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: actions,
          );
          final Widget filtersRight = Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.xl,
            runSpacing: Space.sm,
            children: filters,
          );
          top.add(
            PageActionScope(
              compact: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (leading case final Widget widget) ...<Widget>[
                    widget,
                    const SizedBox(width: Space.sm),
                  ],
                  if (actions.isNotEmpty) actionsLeft,
                  if (leading != null || actions.isNotEmpty)
                    const SizedBox(width: Space.xl),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: filtersRight,
                    ),
                  ),
                ],
              ),
            ),
          );
          top.add(const SizedBox(height: Space.md));
          top.add(rule);
          top.add(const SizedBox(height: Space.xl));
        } else if (wide) {
          if (leading != null || actions.isNotEmpty) {
            // On a desk the way back stays on the left and the actions keep
            // the right, closed by the full-width hairline.
            top.add(
              PageActionScope(
                compact: false,
                child: Row(
                  children: <Widget>[
                    if (leading case final Widget widget)
                      Flexible(child: widget),
                    if (leading != null && actions.isNotEmpty)
                      const SizedBox(width: Space.sm),
                    if (actions.isNotEmpty)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: actionsWrap,
                        ),
                      ),
                  ],
                ),
              ),
            );
            top.add(const SizedBox(height: Space.md));
            top.add(rule);
            top.add(const SizedBox(height: Space.xl));
          }
        } else if (actions.isNotEmpty) {
          // A phone has no back row and no hairline. Its page actions keep
          // their visible words in a full-width wrapping row, so several
          // labelled buttons stack cleanly instead of clipping or hiding
          // behind icons.
          top.add(
            PageActionScope(
              compact: true,
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: actions,
                ),
              ),
            ),
          );
          top.add(SizedBox(height: filters.isEmpty ? Space.lg : Space.sm));
        }

        if (filters.isNotEmpty && !inlineWide) {
          top.add(_PageFilters(children: filters));
          top.add(const SizedBox(height: Space.lg));
        }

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
            56 + cartInset,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: RevealGroup(
                child: Reveal(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[...top, ...children],
                  ),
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

/// The shared filter area: quiet tabs below the page actions, one group per
/// line on a phone and flowing side by side on a desk.
class _PageFilters extends StatelessWidget {
  const _PageFilters({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < children.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: Space.xs),
                children[i],
              ],
            ],
          );
        }
        return Wrap(
          spacing: Space.xl,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: children,
        );
      },
    );
  }
}
