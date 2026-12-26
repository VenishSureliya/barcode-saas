import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_row_button.dart';

/// One sale in the history: where, when, how much, and what was on it.
///
/// The row is the same shape wherever sales are listed, so the history and the
/// dashboard's recent strip read alike. A row is a button because the whole
/// point of the history is opening one sale to see its lines or reprint it.
class BillHistoryRow extends StatelessWidget {
  const BillHistoryRow({
    required this.bill,
    required this.onPressed,
    super.key,
  });

  final BillSummary bill;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String stamp = DateFormat('d MMM, HH:mm').format(bill.soldAt);
    final String items = bill.items == 1
        ? '1 item'
        : '${formatQty(bill.items)} items';
    final String method = bill.paymentMethod == null
        ? items
        : '$items · ${bill.paymentMethod}';
    final bool cancelled = bill.cancelled;

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          bill.outletName,
          style: theme.bodyStrong,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          cancelled ? 'Cancelled · $stamp · $method' : '$stamp · $method',
          style: cancelled
              ? theme.tiny.copyWith(color: theme.dangerText)
              : theme.tiny,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    final Widget total = Text(
      formatPaise(bill.totalPaise),
      style: theme.figure,
      maxLines: 1,
    );

    return AppRowButton(
      onPressed: onPressed,
      label:
          '${bill.cancelled ? 'Cancelled sale' : 'Sale'} at ${bill.outletName}, '
          '$stamp, ${formatPaise(bill.totalPaise)}',
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (constraints.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                details,
                const SizedBox(height: Space.sm),
                total,
              ],
            );
          }
          return Row(
            children: <Widget>[
              Expanded(child: details),
              const SizedBox(width: Space.md),
              total,
            ],
          );
        },
      ),
    );
  }
}
