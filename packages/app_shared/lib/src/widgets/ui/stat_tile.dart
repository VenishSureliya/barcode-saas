import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_panel.dart';
import 'skeleton.dart';

/// One number, its label, and the line of context that makes it mean
/// something.
///
/// The page reads a strip of these before anything else: three or four equal
/// cards answer "how did today go" faster than a paragraph of prose or a wall
/// of ledger rows, and because they share one component their baselines line
/// up across the strip.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    this.memo,
    this.tone = PanelTone.plain,
    this.alert = false,
    super.key,
  });

  final String label;
  final String value;
  final String? memo;

  /// [PanelTone.wash] is for the one tile that leads the strip, so the eye
  /// finds the headline number first.
  final PanelTone tone;

  /// A number that means "something is wrong" (below reorder, for instance).
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      label: memo == null ? '$label, $value' : '$label, $value, $memo',
      child: ExcludeSemantics(
        child: ShadCard(
          padding: const EdgeInsets.all(18),
          backgroundColor: tone == PanelTone.wash ? theme.wash : null,
          rowMainAxisSize: MainAxisSize.max,
          columnCrossAxisAlignment: CrossAxisAlignment.stretch,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(label, style: theme.eyebrow, maxLines: 2),
              const SizedBox(height: Space.sm),
              Text(
                value,
                style: theme.metric.copyWith(
                  fontSize: 24,
                  color: alert ? theme.dangerText : null,
                ),
              ),
              if (memo case final String text) ...<Widget>[
                const SizedBox(height: Space.xs),
                Text(text, style: theme.tiny, maxLines: 2),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The same card with grey bars where its number and context will be.
///
/// Sizes come from the real type scale - the eyebrow, the 24 px figure and the
/// memo line - so a strip of these keeps the height of the strip it replaces.
class StatTileSkeleton extends StatelessWidget {
  const StatTileSkeleton({this.tone = PanelTone.plain, super.key});

  final PanelTone tone;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ExcludeSemantics(
      child: ShadCard(
        padding: const EdgeInsets.all(18),
        backgroundColor: tone == PanelTone.wash ? theme.wash : null,
        rowMainAxisSize: MainAxisSize.max,
        columnCrossAxisAlignment: CrossAxisAlignment.stretch,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SkeletonLine(width: 0.58, height: 11),
            SizedBox(height: Space.sm),
            SkeletonLine(width: 0.72, height: 23),
            SizedBox(height: Space.xs),
            SkeletonLine(width: 0.8, height: 11),
          ],
        ),
      ),
    );
  }
}

/// A strip of [StatTile]s, all the same height within a row.
///
/// Up to six across on a desktop, three or two on a tablet, two on a phone, and
/// one when the text setting is large - and the tiles in a row stretch to the
/// tallest, so a two-line memo on one card does not leave its neighbours short.
class StatStrip extends StatelessWidget {
  const StatStrip({required this.tiles, super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        // Two across on a phone: four full-width cards push the chart below the
        // fold, and the four numbers are meant to be read together. Large text
        // wins over density, because a 24 px figure at 200 % needs the width.
        final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
        final int columns = largeText
            ? 1
            : width >= 1040
            ? (tiles.length > 4 ? 6 : tiles.length)
            : width >= 620
            ? (tiles.length % 3 == 0 ? 3 : 2)
            : width >= 340
            ? 2
            : 1;
        final double gap = Space.md;

        final List<Widget> rows = <Widget>[];
        for (int start = 0; start < tiles.length; start += columns) {
          final int end = (start + columns).clamp(0, tiles.length);
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = start; i < end; i++) ...<Widget>[
                    if (i > start) SizedBox(width: gap),
                    Expanded(child: tiles[i]),
                  ],
                ],
              ),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < rows.length; i++) ...<Widget>[
              if (i > 0) SizedBox(height: gap),
              rows[i],
            ],
          ],
        );
      },
    );
  }
}
