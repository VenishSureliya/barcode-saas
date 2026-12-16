import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// Where one product's stock sits, outlet by outlet.
///
/// The count in the page's strip is the total; the lines here are the same
/// figure split up, so a person can see that four on hand is three here and one
/// across town instead of guessing. The share under each count is what turns two
/// numbers into a picture of the shelves.
class StockBreakdown extends StatelessWidget {
  const StockBreakdown({
    required this.product,
    required this.levels,
    required this.outlets,
    super.key,
  });

  final Product product;
  final List<StockLevel> levels;
  final List<Outlet> outlets;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Map<String, double> byOutlet = <String, double>{
      for (final StockLevel level in levels)
        if (level.productId == product.id) level.outletId: level.qty,
    };
    final double total = byOutlet.values.fold(0, (double sum, double qty) {
      return sum + qty;
    });

    if (outlets.isEmpty) {
      return Text('Open an outlet before recording stock.', style: theme.muted);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < outlets.length; i++) ...<Widget>[
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
          _OutletRow(
            name: outlets[i].name,
            qty: byOutlet[outlets[i].id] ?? 0,
            total: total,
            unit: product.unit,
          ),
        ],
      ],
    );
  }
}

class _OutletRow extends StatelessWidget {
  const _OutletRow({
    required this.name,
    required this.qty,
    required this.total,
    required this.unit,
  });

  final String name;
  final double qty;
  final double total;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    final int share = total <= 0 ? 0 : (qty * 100 / total).round();
    final String count = '${formatQty(qty)} $unit';
    final String memo = qty <= 0 ? 'none here' : '$share% of the stock';

    final Widget shelf = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.body,
    );
    final Widget figure = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          count,
          textAlign: stacked ? TextAlign.start : TextAlign.end,
          style: qty <= 0 ? theme.tiny : theme.figure,
        ),
        const SizedBox(height: 2),
        Text(memo, style: theme.tiny),
      ],
    );

    return Semantics(
      container: true,
      label: '$name, $count, $memo',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    shelf,
                    const SizedBox(height: Space.xs),
                    figure,
                  ],
                )
              : Row(
                  children: <Widget>[
                    Expanded(child: shelf),
                    const SizedBox(width: Space.md),
                    figure,
                  ],
                ),
        ),
      ),
    );
  }
}
