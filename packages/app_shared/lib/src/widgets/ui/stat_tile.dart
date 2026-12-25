import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_surface.dart';

/// One number, its label, and the line of context that makes it mean
/// something.
///
/// The shared metric card: a raised paper card with a short tone rule, a quiet
/// label, the figure and its memo. Cards in one strip stretch to equal height,
/// so a two-line memo never leaves a neighbour short. They carry the dashboard
/// reference's clean analytical cards while staying on the app's warm paper,
/// hairline borders and squircle corners - no shadows.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.label,
    required this.value,
    this.memo,
    this.lead = false,
    this.alert = false,
    super.key,
  });

  final String label;
  final String value;
  final String? memo;

  /// Marks the one tile that leads the strip. Only its rule turns blue.
  final bool lead;

  /// A number that means "something is wrong" (below reorder, for instance).
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Color accent = alert
        ? theme.dangerText
        : lead
        ? theme.colorScheme.primary
        : theme.colorScheme.border;

    return Semantics(
      label: memo == null ? '$label, $value' : '$label, $value, $memo',
      child: ExcludeSemantics(
        child: AppSurface(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.md + 2,
            Space.lg,
            Space.lg,
          ),
          radius: BorderRadius.circular(AppTheme.panelCorner),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                width: 24,
                height: 3,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: accent,
                    shape: const RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.all(Radius.circular(2)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              Text(label, style: theme.eyebrow, maxLines: 2),
              const SizedBox(height: Space.sm),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.metric.copyWith(
                    fontSize: 30,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -1.1,
                    height: 1,
                    color: alert ? theme.dangerText : null,
                  ),
                ),
              ),
              if (memo case final String text) ...<Widget>[
                const SizedBox(height: Space.sm),
                Text(text, style: theme.tiny, maxLines: 2),
              ],
            ],
          ),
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
        // wins over density, because a 30 px figure at 200 % needs the width.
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
        final double gap = Space.lg;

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
              if (i > 0) const SizedBox(height: Space.lg),
              rows[i],
            ],
          ],
        );
      },
    );
  }
}
