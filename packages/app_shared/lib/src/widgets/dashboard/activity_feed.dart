import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_surface.dart';
import '../ui/skeleton.dart';

/// What happened, who did it, and when - in one chronological list.
///
/// Sales and stock belong here beside approvals, because the question an owner
/// asks is "what changed in my business", not "what is in the audit table".
/// Every row names the person, so an approval is attributable.
class ActivityFeed extends StatelessWidget {
  const ActivityFeed({required this.events, this.limit = 8, super.key});

  final List<ActivityEvent> events;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<ActivityEvent> shown = events.take(limit).toList();

    if (shown.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xl),
        child: Text('Nothing has happened yet.', style: theme.muted),
      );
    }

    return Column(
      children: <Widget>[
        for (int i = 0; i < shown.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          _ActivityRow(event: shown[i]),
        ],
      ],
    );
  }
}

/// The feed with the same row rhythm before any event has arrived.
///
/// The 30 px mark, the sentence and the line of time are the shape every real
/// event makes; only the words are missing.
class ActivityFeedSkeleton extends StatelessWidget {
  const ActivityFeedSkeleton({this.rows = 6, super.key});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SkeletonBox(
                  width: 30,
                  height: 30,
                  radius: BorderRadius.all(Radius.circular(8)),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SkeletonLine(width: i.isEven ? 0.78 : 0.62, height: 12),
                        const SizedBox(height: Space.xs + 2),
                        const SkeletonLine(width: 0.34, height: 9),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.event});

  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String sentence = _sentence(event);
    final String when = DateFormat('d MMM, HH:mm').format(event.occurredAt);
    final String? amount = _amount(event);

    return Semantics(
      container: true,
      label:
          '${event.actorName} $sentence, $when${amount == null ? '' : ', $amount'}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AppSurface(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                color: scheme.muted,
                borderColor: const Color(0x00000000),
                radius: BorderRadius.circular(8),
                child: Icon(
                  _icon(event.action),
                  size: 15,
                  color: scheme.mutedForeground,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: event.actorName,
                            style: theme.bodyStrong,
                          ),
                          TextSpan(text: ' $sentence', style: theme.body),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: 2,
                      children: <Widget>[
                        Text(when, style: theme.tiny),
                        if (amount != null)
                          Text(
                            amount,
                            style: theme.tiny.copyWith(
                              color: theme.fg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _icon(String action) {
    if (action == 'sale.recorded') return LucideIcons.receipt;
    if (action.startsWith('stock.transfer')) return LucideIcons.arrowLeftRight;
    if (action.startsWith('stock.')) return LucideIcons.packagePlus;
    if (action.startsWith('join.')) return LucideIcons.userPlus;
    if (action.startsWith('change.')) return LucideIcons.clipboardCheck;
    if (action.startsWith('leave.')) return LucideIcons.logOut;
    if (action.startsWith('product.')) return LucideIcons.tag;
    if (action.startsWith('outlet.')) return LucideIcons.store;
    if (action.startsWith('member.')) return LucideIcons.users;
    return LucideIcons.activity;
  }

  static String _sentence(ActivityEvent event) => switch (event.action) {
    'business.created' => 'opened the business',
    'business.deleted' => 'deleted the business',
    'join.requested' => 'asked to join',
    'join.approved' => 'approved a join request',
    'join.rejected' => 'declined a join request',
    'change.approved' => 'approved a catalogue change',
    'change.rejected' => 'declined a catalogue change',
    'leave.requested' => 'asked the developer to leave',
    'leave.approved' => 'was released from the business',
    'leave.rejected' => 'was refused a leave request',
    'member.activated' => 'restored access for a teammate',
    'member.deactivated' => 'suspended a teammate',
    'outlet.created' => 'opened an outlet',
    'outlet.updated' => 'changed an outlet',
    'product.created' => 'added a product',
    'product.updated' => 'edited a product',
    'sale.recorded' => 'recorded a sale',
    'stock.purchase' => 'recorded stock in',
    'stock.adjustment' => 'adjusted stock',
    'stock.waste' => 'wrote stock off',
    'stock.return' => 'recorded a return',
    'stock.transfer_out' => 'sent stock to another outlet',
    'stock.transfer_in' => 'received stock from another outlet',
    _ => event.action.replaceAll('.', ' '),
  };

  static String? _amount(ActivityEvent event) {
    if (event.action == 'sale.recorded') {
      final Object? total = event.detail['total_paise'];
      if (total is num) return formatPaise(total.toInt());
    }
    if (event.action.startsWith('stock.')) {
      final Object? qty = event.detail['qty'];
      if (qty is num) {
        final double value = qty.toDouble();
        return value < 0 ? '-${formatQty(-value)}' : '+${formatQty(value)}';
      }
    }
    return null;
  }
}
