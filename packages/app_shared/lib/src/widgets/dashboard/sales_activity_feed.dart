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

/// Recent sales as a clean, tappable list: who sold what, where and for how
/// much, followed by cancellations as they happen. Each row opens that sale's
/// bill, with Back bringing the reader home.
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
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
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
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    final bool cancelled = activity.cancelled;
    final String when = DateFormat('d MMM, HH:mm').format(activity.at);
    final String items = activity.items > 0
        ? '${formatQty(activity.items)} '
              '${activity.items == 1 ? 'item' : 'items'}'
        : '';
    final String products = activity.productNames.isEmpty
        ? 'items'
        : activity.productNames.join(', ');
    final String label = cancelled
        ? '${activity.actorName} cancelled the sale of $products at '
              '${activity.outletName}, $when, ${formatPaise(activity.totalPaise)}'
        : '${activity.actorName} sold $products at ${activity.outletName}, '
              '$when, ${formatPaise(activity.totalPaise)}';
    final String? seller = activity.sellerName;
    final bool otherSeller =
        cancelled && seller != null && seller != activity.actorName;
    final TextStyle amountStyle = theme.figure.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: cancelled ? scheme.mutedForeground : null,
      decoration: cancelled ? TextDecoration.lineThrough : null,
    );

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text.rich(
          TextSpan(
            children: <InlineSpan>[
              TextSpan(text: activity.actorName, style: theme.bodyStrong),
              TextSpan(
                text: cancelled ? ' cancelled the sale of ' : ' sold ',
                style: theme.body,
              ),
              TextSpan(text: activity.productSummary, style: theme.bodyStrong),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: Space.sm,
          runSpacing: 2,
          children: <Widget>[
            if (cancelled)
              Text(
                'Cancelled',
                style: theme.tiny.copyWith(
                  color: theme.dangerText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            Text(when, style: theme.tiny),
            Text(activity.outletName, style: theme.tiny),
            if (items.isNotEmpty) Text(items, style: theme.tiny),
            if (otherSeller) Text('sold by $seller', style: theme.tiny),
          ],
        ),
        if (stacked) ...<Widget>[
          const SizedBox(height: Space.xs),
          Text(formatPaise(activity.totalPaise), style: amountStyle),
        ],
      ],
    );

    final Widget trailing = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(formatPaise(activity.totalPaise), maxLines: 1, style: amountStyle),
        const SizedBox(height: 2),
        Icon(LucideIcons.chevronRight, size: 14, color: scheme.mutedForeground),
      ],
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
            horizontal: Space.xs,
            vertical: Space.md,
          ),
          decoration: ShapeDecoration(
            color: state.hovered
                ? scheme.accent
                : AppTheme.hidden(scheme.accent),
            shape: AppTheme.squircle(
              radius: BorderRadius.circular(AppTheme.corner),
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              InitialsAvatar(initials: _initials(activity.actorName), size: 40),
              const SizedBox(width: Space.md),
              Expanded(child: details),
              if (!stacked) ...<Widget>[
                const SizedBox(width: Space.sm),
                trailing,
              ],
            ],
          ),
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
