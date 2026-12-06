import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/app_surface.dart';
import '../ui/skeleton.dart';

/// How many restock tiles fit side by side at [width].
///
/// Shared with [RestockListSkeleton] so the queue keeps its shape while the
/// stock read is in flight.
int _columnsFor(double width) => width >= 1080
    ? 5
    : width >= 860
    ? 4
    : width >= 620
    ? 3
    : width >= 440
    ? 2
    : 1;

/// Products at or below their reorder point, worst first, across all outlets.
///
/// Each item is a tile rather than a table row, so the panel can use the full
/// page width as a restock queue: five items readable at once on a desktop,
/// one per line on a phone. The meter is a short bar next to "3 left", because
/// a length reads faster than a number.
class RestockList extends StatelessWidget {
  const RestockList({required this.items, super.key});

  final List<StockOnHand> items;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text(
          'Everything is above its reorder point.',
          style: theme.muted,
        ),
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final int columns = _columnsFor(width);
        final double gap = Space.md;
        final double tileWidth = (width - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: Space.lg,
          children: <Widget>[
            for (final StockOnHand item in items)
              SizedBox(
                width: tileWidth,
                child: _RestockTile(item: item),
              ),
          ],
        );
      },
    );
  }
}

/// The restock queue before the stock read answers: the same wrap and the same
/// tile rhythm, so the panel keeps its height when the rows arrive.
class RestockListSkeleton extends StatelessWidget {
  const RestockListSkeleton({this.items = 4, super.key});

  final int items;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final int columns = _columnsFor(width);
        final double gap = Space.md;
        final double tileWidth = (width - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: Space.lg,
          children: <Widget>[
            for (int i = 0; i < items; i++)
              SizedBox(width: tileWidth, child: const _RestockTileSkeleton()),
          ],
        );
      },
    );
  }
}

class _RestockTileSkeleton extends StatelessWidget {
  const _RestockTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const <Widget>[
              SkeletonBox(
                width: 28,
                height: 28,
                radius: BorderRadius.all(Radius.circular(8)),
              ),
              SizedBox(width: Space.sm),
              Expanded(child: SkeletonLine(width: 0.78, height: 12)),
            ],
          ),
          const SizedBox(height: Space.md),
          const SkeletonBox(
            width: double.infinity,
            height: 5,
            radius: BorderRadius.all(Radius.circular(999)),
          ),
          const SizedBox(height: Space.sm),
          const SkeletonLine(width: 0.52, height: 12),
          const SizedBox(height: 2),
          const SkeletonLine(width: 0.3, height: 9),
        ],
      ),
    );
  }
}

class _RestockTile extends StatelessWidget {
  const _RestockTile({required this.item});

  final StockOnHand item;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final List<Color> palette = ChartPalette.of(context);
    final Product product = item.product;
    final bool empty = item.qty <= 0;
    final String status = empty
        ? 'Out of stock'
        : '${formatQty(item.qty)} left';
    final double reorderAt = product.reorderPoint <= 0
        ? 1
        : product.reorderPoint;
    final double cover = (item.qty / reorderAt).clamp(0.0, 1.0);

    return Semantics(
      container: true,
      label:
          '${product.name}, reorder at '
          '${formatQty(product.reorderPoint)}, $status',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AppSurface(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  color: empty
                      ? scheme.destructive.withValues(alpha: 0.12)
                      : scheme.muted,
                  borderColor: const Color(0x00000000),
                  radius: BorderRadius.circular(8),
                  child: Icon(
                    empty ? LucideIcons.packageX : LucideIcons.package,
                    size: 14,
                    color: empty ? theme.dangerText : scheme.mutedForeground,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    product.name,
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
              color: empty ? theme.dangerText : palette[2],
              track: empty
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
                    color: empty ? theme.dangerText : theme.fg,
                  ),
                ),
                Text(
                  '· reorder at ${formatQty(product.reorderPoint)}',
                  style: theme.tiny,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(product.category ?? 'No category', style: theme.tiny),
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
        return ClipRSuperellipse(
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
