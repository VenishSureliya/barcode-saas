import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'skeleton.dart';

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
    this.total,
    super.key,
  });

  final List<AppColumn> columns;

  /// One entry per row, one widget per column, in column order.
  final List<List<Widget>> rows;

  final double minWidth;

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
                const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                _TableRow(columns: columns, cells: rows[i]),
              ],
              if (total case final List<Widget> cells) ...<Widget>[
                const ShadSeparator.horizontal(margin: EdgeInsets.zero),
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
}

/// An [AppTable] waiting for its rows.
///
/// The headings are static, so they stay as words: only the cells that need
/// data become bars, in the same tracks and with the same row rhythm. A
/// numeric column gets a shorter bar, flush right, where its figure will sit.
class AppTableSkeleton extends StatelessWidget {
  const AppTableSkeleton({
    required this.columns,
    this.rows = 4,
    this.minWidth = 640,
    super.key,
  });

  final List<AppColumn> columns;
  final int rows;
  final double minWidth;

  static const List<double> _names = <double>[0.72, 0.58, 0.8, 0.64];
  static const List<double> _figures = <double>[0.82, 0.58, 0.7, 0.5];

  @override
  Widget build(BuildContext context) {
    return AppTable(
      minWidth: minWidth,
      columns: columns,
      rows: <List<Widget>>[
        for (int i = 0; i < rows; i++)
          <Widget>[
            for (int c = 0; c < columns.length; c++)
              SkeletonLine(
                width: columns[c].numeric
                    ? _figures[(i + c) % _figures.length]
                    : _names[(i + c) % _names.length],
                height: 11,
                align: columns[c].numeric
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
              ),
          ],
      ],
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
    return Padding(
      padding: EdgeInsets.symmetric(vertical: header ? Space.sm + 2 : Space.md),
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
    return Align(
      alignment: column.numeric ? Alignment.centerRight : Alignment.centerLeft,
      child: DefaultTextStyle.merge(
        textAlign: column.numeric ? TextAlign.right : TextAlign.left,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: child,
      ),
    );
  }
}
