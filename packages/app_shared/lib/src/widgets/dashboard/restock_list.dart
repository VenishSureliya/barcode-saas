import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';
import '../ui/button_label.dart';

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
          height: 48,
          leading: const Icon(LucideIcons.truck, size: 16),
          onPressed: () {},
          child: const ButtonLabel('Create purchase order'),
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
    final String status = item.outOfStock
        ? 'Out of stock'
        : '${item.left} left';
    // At 200 % text the phone row has no room for a right-hand status, so it
    // moves under the product name rather than being clipped.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget statusText = Text(
      status,
      style: theme.bodyStrong.copyWith(
        color: item.outOfStock ? theme.dangerText : theme.fg,
      ),
    );

    return Semantics(
      container: true,
      label: '${item.name}, ${item.sku}, reorder at ${item.reorderAt}, $status',
      child: ExcludeSemantics(
        child: Padding(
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
                      ? theme.dangerText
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
                      maxLines: stacked ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${item.sku} · reorder at ${item.reorderAt}',
                      style: theme.tiny,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (stacked) ...<Widget>[
                      const SizedBox(height: 2),
                      statusText,
                    ],
                  ],
                ),
              ),
              if (!stacked) ...<Widget>[
                const SizedBox(width: Space.sm),
                statusText,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
