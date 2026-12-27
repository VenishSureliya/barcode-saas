import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// One column of an [AppTable].
class AppColumn {
  const AppColumn(
    this.label, {
    this.flex = 1,
    this.numeric = false,
    this.width,
  });

  /// The heading. Keep it to one or two words: it is repeated on every row's
  /// numbers, not read as a sentence.
  final String label;

  /// Share of the leftover width. Ignored when [width] is set.
  final int flex;

  /// Money and counts line up on the right, like a ledger.
  final bool numeric;

  /// A fixed track for a control, or a column that must not shrink.
  final double? width;
}

/// A table: one header row, then one row per record, with the tracks shared so
/// a number sits under its own heading.
///
/// Every screen that compares records uses this instead of stacking label and
/// value in each row. Below [minWidth] the table scrolls sideways rather than
/// crushing seven columns into a phone, which keeps the headings attached to
/// their numbers.
class AppTable extends StatelessWidget {
  const AppTable({
    required this.columns,
    required this.rows,
    this.minWidth = 640,
    this.stackBelow,
    this.total,
    super.key,
  });

  final List<AppColumn> columns;

  /// One entry per row, one widget per column, in column order.
  final List<List<Widget>> rows;

  final double minWidth;

  /// Below this available width the table switches from columns to a stacked
  /// row per record, so no column is pushed off the right edge. A multi-column
  /// ledger whose columns can shrink keeps scrolling sideways instead.
  final double? stackBelow;

  /// An optional row drawn after a heavier rule, in the same tracks: the
  /// column totals, usually.
  final List<Widget>? total;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    assert(
      rows.every((List<Widget> row) => row.length == columns.length),
      'every row needs one widget per column',
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double available = constraints.maxWidth;
        // At 200 % text a multi-column row truncates every name and amount it
        // squeezes, so the table switches to labelled stacked records with
        // wrapping text, exactly as it already does on a narrow screen.
        final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
        final bool stack =
            largeText || (stackBelow != null && available < stackBelow!);
        if (stack) {
          return _StackedTable(columns: columns, rows: rows, total: total);
        }
        final double width = available < minWidth ? minWidth : available;

        final Widget table = SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _TableRow(
                columns: columns,
                cells: <Widget>[
                  for (final AppColumn column in columns)
                    Text(column.label, style: theme.eyebrow),
                ],
                header: true,
              ),
              for (int i = 0; i < rows.length; i++) ...<Widget>[
                _rule(theme, strong: i == 0),
                _TableRow(columns: columns, cells: rows[i]),
              ],
              if (total case final List<Widget> cells) ...<Widget>[
                _rule(theme, strong: true),
                _TableRow(columns: columns, cells: cells),
              ],
            ],
          ),
        );

        if (width == available) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: table,
        );
      },
    );
  }

  /// The rule between rows. A header closes with the border colour; the total
  /// gets a stronger ink line so it reads as a sum rather than another row.
  Widget _rule(ShadThemeData theme, {required bool strong}) {
    return Container(
      height: 1,
      color: strong
          ? theme.colorScheme.foreground.withValues(alpha: .22)
          : theme.colorScheme.border,
    );
  }
}

/// One record per block on a narrow screen: the lead cell first, then every
/// labelled field underneath so the Access column stays visible.
class _StackedTable extends StatelessWidget {
  const _StackedTable({required this.columns, required this.rows, this.total});

  final List<AppColumn> columns;
  final List<List<Widget>> rows;
  final List<Widget>? total;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Widget table = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < rows.length; i++) ...<Widget>[
          if (i > 0) Container(height: 1, color: theme.colorScheme.border),
          _StackedRow(columns: columns, cells: rows[i]),
        ],
        if (total case final List<Widget> cells) ...<Widget>[
          Container(
            height: 1,
            color: theme.colorScheme.foreground.withValues(alpha: .22),
          ),
          _StackedRow(columns: columns, cells: cells),
        ],
      ],
    );
    return table;
  }
}

class _StackedRow extends StatelessWidget {
  const _StackedRow({required this.columns, required this.cells});

  final List<AppColumn> columns;
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Aligned(column: columns.first, child: cells.first),
          for (int c = 1; c < columns.length; c++)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: columns[c].label.isEmpty
                  ? Align(alignment: Alignment.centerRight, child: cells[c])
                  : largeText
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(columns[c].label, style: theme.eyebrow),
                        const SizedBox(height: Space.xxs),
                        Align(alignment: Alignment.centerLeft, child: cells[c]),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 88,
                          child: Text(columns[c].label, style: theme.eyebrow),
                        ),
                        Expanded(
                          child: DefaultTextStyle.merge(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: cells[c],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.columns,
    required this.cells,
    this.header = false,
  });

  final List<AppColumn> columns;
  final List<Widget> cells;
  final bool header;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        vertical: header ? Space.sm + 2 : Space.md + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          for (int i = 0; i < columns.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: Space.md),
            if (columns[i].width case final double fixed)
              SizedBox(
                width: fixed,
                child: _Aligned(column: columns[i], child: cells[i]),
              )
            else
              Expanded(
                flex: columns[i].flex,
                child: _Aligned(column: columns[i], child: cells[i]),
              ),
          ],
        ],
      ),
    );
  }
}

/// Numbers sit flush right, names flush left, and both stay on one line: a
/// table whose cells wrap stops being a table.
class _Aligned extends StatelessWidget {
  const _Aligned({required this.column, required this.child});

  final AppColumn column;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    return Align(
      alignment: column.numeric ? Alignment.centerRight : Alignment.centerLeft,
      child: largeText
          ? DefaultTextStyle.merge(
              textAlign: column.numeric ? TextAlign.right : TextAlign.left,
              child: child,
            )
          : DefaultTextStyle.merge(
              textAlign: column.numeric ? TextAlign.right : TextAlign.left,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: child,
            ),
    );
  }
}
