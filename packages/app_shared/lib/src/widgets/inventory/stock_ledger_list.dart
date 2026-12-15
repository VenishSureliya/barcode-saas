import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_surface.dart';

/// One day of movements, under its own heading, with the day's totals.
///
/// The heading is the answer to "how much moved today", and the rows under it
/// are the answer to "which ones". Keeping both on one line means the count can
/// be checked against the list without a second query or a mental sum.
class LedgerDayGroup extends StatelessWidget {
  const LedgerDayGroup({required this.day, required this.today, super.key});

  final StockLedgerDay day;

  /// Used only to say "Today" instead of a date; the grouping itself is done
  /// by the core function, not by comparing clocks here.
  final DateTime today;

  String get _heading {
    final DateTime date = day.day;
    if (date == DateTime(today.year, today.month, today.day)) return 'Today';
    if (date ==
        DateTime(
          today.year,
          today.month,
          today.day,
        ).subtract(const Duration(days: 1))) {
      return 'Yesterday';
    }
    return DateFormat('EEE d MMM').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
          child: Semantics(
            header: true,
            label:
                '$_heading, ${formatQty(day.qtyIn)} in, '
                '${formatQty(day.qtyOut)} out',
            child: ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: <Widget>[
                  Expanded(child: Text(_heading, style: theme.eyebrow)),
                  Text(
                    '+${formatQty(day.qtyIn)} in · '
                    '${formatQty(day.qtyOut)} out',
                    style: theme.tiny,
                  ),
                ],
              ),
            ),
          ),
        ),
        AppSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < day.entries.length; i++) ...<Widget>[
                if (i > 0)
                  Container(height: 1, color: theme.colorScheme.border),
                LedgerRow(entry: day.entries[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One movement: what moved, where, by how much, and who did it.
class LedgerRow extends StatelessWidget {
  const LedgerRow({required this.entry, super.key});

  final StockLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String signed = entry.isIn
        ? '+${formatQty(entry.qty)}'
        : '−${formatQty(-entry.qty)}';
    final String unit = entry.unit.isEmpty ? '' : ' ${entry.unit}';
    final String when = DateFormat('HH:mm').format(entry.createdAt);
    // A colleague's name is visible only to an owner. A dash says "recorded,
    // but not shown to you" instead of a blank that reads like a defect.
    final String actor = entry.actorName ?? '—';

    return Semantics(
      container: true,
      label:
          '${movementLabel(entry.kind)}, ${entry.productName}, '
          '$signed$unit at ${entry.outletName}, $when, by $actor',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              AppSurface(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                color: theme.quiet,
                borderColor: const Color(0x00000000),
                radius: BorderRadius.circular(10),
                child: Icon(
                  entry.isIn
                      ? LucideIcons.arrowDownLeft
                      : LucideIcons.arrowUpRight,
                  size: 14,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.productName,
                      style: theme.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${movementLabel(entry.kind)} · ${entry.outletName} · '
                      '$when · $actor',
                      style: theme.tiny,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Text('$signed$unit', style: theme.figure),
            ],
          ),
        ),
      ),
    );
  }
}
