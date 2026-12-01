import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/skeleton.dart';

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
    return Column(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          _LedgerRow(entry: entries[i]),
        ],
      ],
    );
  }
}

/// The ledger before its numbers arrive: the same label, memo and figure
/// tracks, with the same rule between rows and the same stacking when the text
/// setting is large.
class MetricLedgerSkeleton extends StatelessWidget {
  const MetricLedgerSkeleton({this.entries = 3, super.key});

  final int entries;

  @override
  Widget build(BuildContext context) {
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget label = const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SkeletonLine(width: 0.5, height: 12),
        SizedBox(height: 2),
        SkeletonLine(width: 0.78, height: 9),
      ],
    );

    const Widget value = SizedBox(
      width: 88,
      child: SkeletonLine(
        width: 0.86,
        height: 19,
        align: Alignment.centerRight,
      ),
    );

    return ExcludeSemantics(
      child: Column(
        children: <Widget>[
          for (int i = 0; i < entries; i++) ...<Widget>[
            if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        label,
                        const SizedBox(height: Space.sm),
                        Align(alignment: Alignment.centerLeft, child: value),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        Expanded(child: label),
                        const SizedBox(width: Space.sm),
                        value,
                      ],
                    ),
            ),
          ],
        ],
      ),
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
      maxLines: 1,
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      style: theme.figure.copyWith(
        fontSize: 20,
        height: 1.1,
        color: entry.alert ? theme.dangerText : theme.fg,
      ),
    );

    final Widget label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          entry.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.bodyStrong,
        ),
        const SizedBox(height: 2),
        Text(
          entry.memo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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
