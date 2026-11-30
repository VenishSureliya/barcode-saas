import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';
import '../ui/button_label.dart';

/// Products below their reorder point, worst first.
///
/// Each item is a tile rather than a table row, so the panel can use the full
/// page width as a restock queue: five items readable at once on a desktop,
/// one per line on a phone. The meter is days-of-cover shorthand - a short bar
/// next to "3 left" says more than the number alone.
class RestockList extends StatelessWidget {
  const RestockList({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final int columns = width >= 1080
            ? 5
            : width >= 860
            ? 4
            : width >= 620
            ? 3
            : width >= 440
            ? 2
            : 1;
        final double gap = Space.md;
        final double tileWidth = (width - gap * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: gap,
              runSpacing: Space.lg,
              children: <Widget>[
                for (final RestockItem item in needsRestocking)
                  SizedBox(
                    width: tileWidth,
                    child: _RestockTile(item: item),
                  ),
              ],
            ),
            const SizedBox(height: Space.lg),
            ShadButton.outline(
              width: double.infinity,
              height: 48,
              leading: const Icon(LucideIcons.truck, size: 16),
              onPressed: () {},
              child: const ButtonLabel('Create purchase order'),
            ),
          ],
        );
      },
    );
  }
}

class _RestockTile extends StatelessWidget {
  const _RestockTile({required this.item});

  final RestockItem item;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final List<Color> palette = ChartPalette.of(context);
    final String status = item.outOfStock
        ? 'Out of stock'
        : '${item.left} left';
    final double cover = item.outOfStock
        ? 0
        : (item.left / item.reorderAt).clamp(0.0, 1.0);

    return Semantics(
      container: true,
      label: '${item.name}, ${item.sku}, reorder at ${item.reorderAt}, $status',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: item.outOfStock
                        ? scheme.destructive.withValues(alpha: 0.12)
                        : scheme.muted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    item.outOfStock
                        ? LucideIcons.packageX
                        : LucideIcons.package,
                    size: 14,
                    color: item.outOfStock
                        ? theme.dangerText
                        : scheme.mutedForeground,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyStrong,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            // Empty stock keeps a tinted track instead of a full red bar: the
            // bar measures what is left, so a longer bar must never mean worse.
            _CoverMeter(
              value: cover,
              color: item.outOfStock ? theme.dangerText : palette[2],
              track: item.outOfStock
                  ? scheme.destructive.withValues(alpha: 0.18)
                  : scheme.muted,
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.sm,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: <Widget>[
                Text(
                  status,
                  style: theme.figure.copyWith(
                    fontSize: 15,
                    color: item.outOfStock ? theme.dangerText : theme.fg,
                  ),
                ),
                Text('· reorder at ${item.reorderAt}', style: theme.tiny),
              ],
            ),
            const SizedBox(height: 2),
            Text(item.sku, style: theme.tiny),
          ],
        ),
      ),
    );
  }
}

class _CoverMeter extends StatelessWidget {
  const _CoverMeter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          child: Stack(
            children: <Widget>[
              Container(height: 5, color: track),
              Container(
                height: 5,
                width: constraints.maxWidth * value,
                color: color,
              ),
            ],
          ),
        );
      },
    );
  }
}
