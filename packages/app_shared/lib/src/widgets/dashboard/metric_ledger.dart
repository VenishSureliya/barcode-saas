import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// The four headline numbers as a ledger rather than four unrelated cards.
///
/// Values are right-aligned and tabular, so the eye compares them down a column
/// the way it would on a stock sheet. The label and its memo stay left, where a
/// shopkeeper looks first, and the movement sits under the value so a row is
/// one sentence instead of four fragments.
class MetricLedger extends StatelessWidget {
  const MetricLedger({this.entries = kpis, super.key});

  final List<Kpi> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          _LedgerRow(kpi: entries[i]),
        ],
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.kpi});

  final Kpi kpi;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    // At 200 % text there is no room for a value column beside the label, so
    // the value moves under it and keeps its full size.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    final Color accent = kpi.alert ? theme.dangerText : theme.link;

    final Widget value = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          kpi.value,
          maxLines: 1,
          style: theme.figure.copyWith(fontSize: 20, height: 1.1),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(LucideIcons.arrowUpRight, size: 12, color: accent),
            const SizedBox(width: 2),
            Text(
              kpi.delta,
              style: theme.tiny.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );

    return Semantics(
      container: true,
      label: '${kpi.label}, ${kpi.value}, ${kpi.delta}, ${kpi.hint}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: kpi.alert
                          ? scheme.destructive.withValues(alpha: 0.12)
                          : scheme.muted,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      kpi.icon,
                      size: 15,
                      color: kpi.alert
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
                          kpi.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.bodyStrong,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          kpi.hint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.tiny,
                        ),
                      ],
                    ),
                  ),
                  if (!stacked) ...<Widget>[
                    const SizedBox(width: Space.sm),
                    value,
                  ],
                ],
              ),
              if (stacked) ...<Widget>[
                const SizedBox(height: Space.sm),
                Padding(padding: const EdgeInsets.only(left: 42), child: value),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
