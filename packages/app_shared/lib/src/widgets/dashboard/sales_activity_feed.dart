import 'dart:math' as math;

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/initials_avatar.dart';

/// Recent sales and cancellations as a clean, tappable list: the actor's
/// initials, what happened, which items, where and when, whether it was paid
/// or cancelled, and the amount. Each row opens that sale's bill, with Back
/// bringing the reader home.
class SalesActivityFeed extends StatelessWidget {
  const SalesActivityFeed({required this.activities, this.onOpen, super.key});

  final List<SaleActivity> activities;
  final ValueChanged<SaleActivity>? onOpen;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    if (activities.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text(
          'No sales recorded yet. Ring one up from Scan or Cart.',
          style: theme.muted,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < activities.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: Space.sm),
          _SaleRow(activity: activities[i], onOpen: onOpen),
        ],
      ],
    );
  }
}

class _SaleRow extends StatelessWidget {
  const _SaleRow({required this.activity, required this.onOpen});

  final SaleActivity activity;
  final ValueChanged<SaleActivity>? onOpen;

  void _open(BuildContext context) {
    if (onOpen case final ValueChanged<SaleActivity> callback) {
      callback(activity);
      return;
    }
    context.go(AppPath.bill(activity.saleId), extra: AppPath.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool cancelled =
        activity.kind == SaleActivityKind.cancellation ||
        activity.paymentStatus == BillPaymentStatus.cancelled;
    final String status = cancelled
        ? BillPaymentStatus.cancelled.label
        : activity.paymentStatus.label;
    final String? customerName = activity.customerName?.trim();
    final String? customer = customerName == null || customerName.isEmpty
        ? null
        : customerName;
    final String title = switch (activity.kind) {
      SaleActivityKind.sale =>
        customer == null ? 'Sold item' : 'Sold item to $customer',
      SaleActivityKind.cancellation => 'Cancelled sale',
    };
    final String verb = switch (activity.kind) {
      SaleActivityKind.sale => 'sold',
      SaleActivityKind.cancellation => 'cancelled the sale of',
    };
    final bool hasBill =
        activity.billNo != null && activity.billNo!.trim().isNotEmpty;
    final String reference = billReference(activity.saleId, activity.billNo);
    final String? due = !cancelled && activity.outstandingPaise > 0
        ? '${formatPaise(activity.outstandingPaise)} due'
        : null;
    final String when = DateFormat('d MMM, HH:mm').format(activity.at);
    final String items = activity.items > 0
        ? '${formatQty(activity.items)} '
              '${activity.items == 1 ? 'item' : 'items'}'
        : '';
    final String products = activity.productNames.isEmpty
        ? 'items'
        : activity.productNames.join(', ');
    final String? seller = activity.sellerName;
    final bool otherSeller =
        cancelled && seller != null && seller != activity.actorName;
    final String label =
        '${activity.actorName} $verb $products'
        '${customer != null && !cancelled ? ' to $customer' : ''}'
        ' at ${activity.outletName}, $status, $when, '
        '${formatPaise(activity.totalPaise)}'
        '${due != null ? ', $due' : ''}'
        '${hasBill ? ', bill $reference' : ''}'
        '${items.isNotEmpty ? ', $items' : ''}'
        '${customer != null && cancelled ? ', for $customer' : ''}'
        '${otherSeller ? ', sold by $seller' : ''}';
    final TextStyle amountStyle = theme.figure.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w600,
      color: cancelled ? scheme.mutedForeground : theme.fg,
      decoration: cancelled ? TextDecoration.lineThrough : null,
    );
    final TextStyle activityStyle = theme.tiny.copyWith(
      color: scheme.mutedForeground,
      fontWeight: FontWeight.w600,
    );
    final TextStyle productStyle = theme.bodyStrong.copyWith(
      fontSize: 15.5,
      height: 1.35,
    );
    final TextStyle statusStyle = theme.tiny.copyWith(
      color: cancelled ? theme.dangerText : theme.fg,
      fontWeight: FontWeight.w600,
    );
    final TextStyle metaStyle = theme.tiny;
    final bool reduced = Motion.reduced(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool stacked =
            MediaQuery.textScalerOf(context).scale(14) > 19 ||
            constraints.maxWidth < 300;

        final Widget details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(title, style: activityStyle),
            const SizedBox(height: Space.xxs),
            Text(activity.productSummary, style: productStyle, softWrap: true),
            const SizedBox(height: Space.xs),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.xxs,
              children: <Widget>[
                Text(status, style: statusStyle),
                Text(when, style: metaStyle),
                Text(activity.outletName, style: metaStyle),
                if (items.isNotEmpty) Text(items, style: metaStyle),
                if (hasBill) Text('Bill $reference', style: metaStyle),
                if (due != null)
                  Text(
                    due,
                    style: theme.tiny.copyWith(
                      color: theme.fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (customer != null && cancelled)
                  Text('Customer $customer', style: metaStyle),
                if (otherSeller) Text('sold by $seller', style: metaStyle),
              ],
            ),
            if (stacked) ...<Widget>[
              const SizedBox(height: Space.xs),
              Text(
                formatPaise(activity.totalPaise),
                style: amountStyle,
                softWrap: true,
              ),
            ],
          ],
        );

        final Widget avatar = ShadTooltip(
          builder: (BuildContext context) => Text(activity.actorName),
          effects: reduced
              ? const <AnimateEffect<dynamic>>[]
              : const <AnimateEffect<dynamic>>[
                  FadeEffect(duration: Motion.base, curve: Motion.standard),
                ],
          duration: Motion.of(context, Motion.base),
          reverseDuration: Motion.of(context, Motion.fast),
          child: InitialsAvatar(initials: _initials(activity.actorName)),
        );

        return AppPressable(
          onTap: () => _open(context),
          label: label,
          excludeSemantics: true,
          builder: (BuildContext context, PressableState state) {
            return AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm,
                vertical: Space.md,
              ),
              decoration: ShapeDecoration(
                color: state.hovered
                    ? scheme.accent
                    : AppTheme.hidden(scheme.accent),
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(AppTheme.corner),
                  color: state.focused
                      ? scheme.ring
                      : AppTheme.hidden(scheme.ring),
                  width: 2,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  avatar,
                  const SizedBox(width: Space.md),
                  Expanded(child: details),
                  if (!stacked) ...<Widget>[
                    const SizedBox(width: Space.sm),
                    Text(
                      formatPaise(activity.totalPaise),
                      style: amountStyle,
                      textAlign: TextAlign.right,
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

String _initials(String name) {
  final List<String> words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((String word) => word.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first
        .substring(0, math.min(2, words.first.length))
        .toUpperCase();
  }
  return '${words.first[0]}${words.last[0]}'.toUpperCase();
}
