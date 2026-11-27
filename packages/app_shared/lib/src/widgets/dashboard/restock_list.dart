import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// Products below their reorder point, worst first.
class RestockList extends StatelessWidget {
  const RestockList({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < needsRestocking.length; i++) ...<Widget>[
          if (i > 0)
            const ShadSeparator.horizontal(
              margin: EdgeInsets.symmetric(vertical: 2),
            ),
          _RestockRow(item: needsRestocking[i]),
        ],
        const SizedBox(height: Space.md),
        ShadButton.outline(
          width: double.infinity,
          leading: const Icon(LucideIcons.truck, size: 16),
          onPressed: () {},
          child: const Text('Create purchase order'),
        ),
      ],
    );
  }
}

class _RestockRow extends StatelessWidget {
  const _RestockRow({required this.item});

  final RestockItem item;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: item.outOfStock
                  ? scheme.destructive.withValues(alpha: 0.12)
                  : scheme.muted,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              item.outOfStock ? LucideIcons.packageX : LucideIcons.package,
              size: 15,
              color: item.outOfStock
                  ? scheme.destructive
                  : scheme.mutedForeground,
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.name,
                  style: theme.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.sku} · reorder at ${item.reorderAt}',
                  style: theme.tiny,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            item.outOfStock ? 'Out of stock' : '${item.left} left',
            style: theme.bodyStrong.copyWith(
              color: item.outOfStock ? scheme.destructive : theme.fg,
            ),
          ),
        ],
      ),
    );
  }
}
