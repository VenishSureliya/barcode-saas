import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_row_button.dart';
import 'bill_status.dart';

/// One sale in the history: its bill number, customer, status, amount and
/// where/when it happened.
///
/// The row is the same shape wherever sales are listed, so the history and the
/// dashboard's recent strip read alike. A row is a button because the whole
/// point of the history is opening one sale to see its lines or share it.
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
    final BillPaymentStatus status = billStatusOf(
      cancelled: bill.cancelled,
      status: bill.paymentStatus,
    );
    final bool cancelled = status == BillPaymentStatus.cancelled;
    final String? rawCustomer = bill.customerName?.trim();
    final String? customer = rawCustomer == null || rawCustomer.isEmpty
        ? null
        : rawCustomer;
    final int due = cancelled || bill.outstandingPaise < 0
        ? 0
        : bill.outstandingPaise;
    final String items = bill.items == 1
        ? '1 item'
        : '${formatQty(bill.items)} items';
    final String? rawMethod = bill.paymentMethod?.trim();
    final String method = rawMethod == null || rawMethod.isEmpty
        ? ''
        : paymentMethodLabel(rawMethod);
    final String activity = method.isEmpty ? items : '$items · $method';

    final String label =
        'Bill ${bill.reference}'
        '${customer == null ? '' : ', $customer'}'
        ', ${status.label}'
        '${due > 0 ? ', ${formatPaise(due)} due' : ''}'
        ', ${formatPaise(bill.totalPaise)}'
        ', $stamp, ${bill.outletName}, $activity';

    final TextStyle amountStyle = theme.figure.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: cancelled ? theme.colorScheme.mutedForeground : theme.fg,
      decoration: cancelled ? TextDecoration.lineThrough : null,
    );

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              bill.reference,
              style: theme.bodyStrong.copyWith(fontSize: 15.5, height: 1.3),
              softWrap: true,
            ),
            BillStatusAtom(status: status),
          ],
        ),
        if (customer != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(customer, style: theme.body, softWrap: true),
        ],
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (due > 0)
              Text(
                '${formatPaise(due)} due',
                style: theme.tiny.copyWith(
                  color: theme.link,
                  fontWeight: FontWeight.w600,
                ),
              ),
            Text(bill.outletName, style: theme.tiny, softWrap: true),
            Text(stamp, style: theme.tiny),
            Text(activity, style: theme.tiny),
          ],
        ),
      ],
    );

    final Widget total = Text(
      formatPaise(bill.totalPaise),
      style: amountStyle,
      softWrap: true,
    );

    return AppRowButton(
      onPressed: onPressed,
      label: label,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool largeText =
              MediaQuery.textScalerOf(context).scale(14) > 19;
          if (constraints.maxWidth < 420 || largeText) {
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
            crossAxisAlignment: CrossAxisAlignment.start,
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
