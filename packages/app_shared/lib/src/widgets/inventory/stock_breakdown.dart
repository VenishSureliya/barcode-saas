import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_surface.dart';

/// Where one product's stock sits, outlet by outlet.
///
/// The total is the number the row in the catalogue showed; the lines below it
/// are the same figure split up, so a person can see that four on hand is
/// three here and one across town instead of guessing.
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

    return Semantics(
      container: true,
      label:
          'Stock on hand ${formatQty(total)} ${product.unit} across '
          '${outlets.length} outlets',
      child: ExcludeSemantics(
        child: AppSurface(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('On hand', style: theme.eyebrow),
                        const SizedBox(height: Space.xs),
                        Text(
                          '${formatQty(total)} ${product.unit}',
                          style: theme.metric,
                        ),
                      ],
                    ),
                  ),
                  Text('${outlets.length} outlets', style: theme.tiny),
                ],
              ),
              const SizedBox(height: Space.lg),
              if (outlets.isEmpty)
                Text(
                  'Open an outlet before recording stock.',
                  style: theme.muted,
                )
              else
                for (int i = 0; i < outlets.length; i++) ...<Widget>[
                  if (i > 0)
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            outlets[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.body,
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Text(
                          '${formatQty(byOutlet[outlets[i].id] ?? 0)} '
                          '${product.unit}',
                          style: (byOutlet[outlets[i].id] ?? 0) <= 0
                              ? theme.tiny
                              : theme.figure,
                        ),
                      ],
                    ),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
