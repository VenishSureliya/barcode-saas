import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// Stock split by category as one part-to-whole ribbon, with the figures in a
/// legend underneath.
///
/// Five separate progress bars make the reader compare five scales; one ribbon
/// answers "how is the stock divided?" in a glance, and the legend carries the
/// exact values. Every legend entry is its own semantics sentence and the
/// percentage is written out, so neither colour nor length is the only signal.
class CategoryBreakdown extends StatelessWidget {
  const CategoryBreakdown({super.key});

  @override
  Widget build(BuildContext context) {
    final List<Color> palette = ChartPalette.of(context);

    final String summary = categories
        .map(
          (CategoryStock category) =>
              '${category.name} ${(category.share * 100).round()} percent',
        )
        .join(', ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          label: 'Stock by category: $summary',
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: Row(
                children: <Widget>[
                  for (int i = 0; i < categories.length; i++)
                    Expanded(
                      flex: (categories[i].share * 1000).round(),
                      child: Container(
                        height: 14,
                        margin: EdgeInsets.only(
                          right: i == categories.length - 1 ? 0 : 3,
                        ),
                        color: palette[i],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        // One column: five categories are short enough to read down, and the
        // value under each name has room to stay legible.
        Column(
          children: <Widget>[
            for (int i = 0; i < categories.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i == categories.length - 1 ? 0 : Space.md,
                ),
                child: _LegendEntry(category: categories[i], color: palette[i]),
              ),
          ],
        ),
      ],
    );
  }
}

class _LegendEntry extends StatelessWidget {
  const _LegendEntry({required this.category, required this.color});

  final CategoryStock category;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int percent = (category.share * 100).round();

    return Semantics(
      label:
          '${category.name}, ${compactMoney(category.value)}, '
          '$percent percent of stock value',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.bodyStrong,
                  ),
                ),
                const SizedBox(width: Space.xs),
                Text(
                  '$percent%',
                  style: theme.figure.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: Space.md),
              child: Text(compactMoney(category.value), style: theme.tiny),
            ),
          ],
        ),
      ),
    );
  }
}
