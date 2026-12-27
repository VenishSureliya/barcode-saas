import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One line of the ledger: a label, a memo, a number.
@immutable
class LedgerEntry {
  const LedgerEntry({
    required this.label,
    required this.value,
    required this.memo,
    this.alert = false,
  });

  final String label;
  final String value;

  /// The sentence that explains the number, in the same row.
  final String memo;

  /// Reserved for a value that needs attention - red, and never for growth.
  final bool alert;
}

/// The headline numbers as a ledger rather than unrelated cards.
///
/// Values are right-aligned and tabular, so the eye compares them down a column
/// the way it would on a stock sheet. A row is one sentence for a screen reader
/// instead of four fragments read in source order.
class MetricLedger extends StatelessWidget {
  const MetricLedger({required this.entries, super.key});

  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
          _LedgerRow(entry: entries[i]),
        ],
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});

  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    // At 200 % text there is no room for a value column beside the label, so
    // the value moves under it and keeps its full size.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget value = Text(
      entry.value,
      maxLines: stacked ? null : 1,
      overflow: stacked ? TextOverflow.visible : null,
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      style: theme.figure.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w400,
        height: 1.1,
        color: entry.alert ? theme.dangerText : theme.fg,
      ),
    );

    final Widget label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          entry.label,
          maxLines: stacked ? null : 2,
          overflow: stacked ? TextOverflow.visible : TextOverflow.ellipsis,
          style: theme.bodyStrong,
        ),
        const SizedBox(height: 3),
        Text(
          entry.memo,
          maxLines: stacked ? null : 1,
          overflow: stacked ? TextOverflow.visible : TextOverflow.ellipsis,
          style: theme.tiny,
        ),
      ],
    );

    return Semantics(
      container: true,
      label: '${entry.label}, ${entry.value}, ${entry.memo}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    label,
                    const SizedBox(height: Space.sm),
                    value,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(child: label),
                    const SizedBox(width: Space.sm),
                    value,
                  ],
                ),
        ),
      ),
    );
  }
}
