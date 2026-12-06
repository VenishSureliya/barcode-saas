import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// Reading a movement kind in the shopkeeper's words.
String movementLabel(String kind) => switch (kind) {
  'purchase' => 'Received',
  'return' => 'Returned',
  'waste' => 'Damaged or lost',
  'adjustment' => 'Adjusted',
  'sale' => 'Sold',
  'transfer_in' => 'Received from another outlet',
  'transfer_out' => 'Sent to another outlet',
  _ => 'Moved',
};

/// The ledger behind one product's stock.
///
/// Newest first, because the question is usually "what happened recently".
/// Each line says what changed, where, and why, so a count can be checked
/// instead of trusted.
class ProductMovements extends StatelessWidget {
  const ProductMovements({
    required this.product,
    required this.movements,
    required this.outlets,
    super.key,
  });

  final Product product;
  final List<StockMovement> movements;
  final List<Outlet> outlets;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Map<String, String> outletNames = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };

    if (movements.isEmpty) {
      return Text(
        'No stock has moved yet. Use Stock to record what is on the shelf.',
        style: theme.muted,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < movements.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Semantics(
              container: true,
              label:
                  '${movementLabel(movements[i].kind)} '
                  '${formatQty(movements[i].qty)} ${product.unit} at '
                  '${outletNames[movements[i].outletId] ?? 'an outlet'}, '
                  '${DateFormat('d MMM, HH:mm').format(movements[i].createdAt)}',
              child: ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            movementLabel(movements[i].kind),
                            style: theme.bodyStrong,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${outletNames[movements[i].outletId] ?? 'An outlet'}'
                            ' · ${DateFormat('d MMM, HH:mm').format(movements[i].createdAt)}',
                            maxLines: 2,
                            style: theme.tiny,
                          ),
                          if (movements[i].note case final String note)
                            if (note.trim().isNotEmpty) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(note, maxLines: 2, style: theme.tiny),
                            ],
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Text(
                      movements[i].qty > 0
                          ? '+${formatQty(movements[i].qty)}'
                          : formatQty(movements[i].qty),
                      style: theme.figure,
                    ),
                    const SizedBox(width: 2),
                    Text(product.unit, style: theme.tiny),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
