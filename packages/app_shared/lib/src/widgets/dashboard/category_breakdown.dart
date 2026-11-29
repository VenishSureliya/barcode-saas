import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// Stock split by category, with a share bar per row.
///
/// Each row is one semantics node: the percentage is written out, so the bar
/// length and the colour dot are never the only way to read the value.
class CategoryBreakdown extends StatelessWidget {
  const CategoryBreakdown({super.key});

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final List<Color> palette = ChartPalette.of(context);

    return Column(
      children: <Widget>[
        for (int i = 0; i < categories.length; i++)
          _CategoryRow(
            category: categories[i],
            color: palette[i],
            theme: theme,
            scheme: scheme,
          ),
      ],
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.color,
    required this.theme,
    required this.scheme,
  });

  final CategoryStock category;
  final Color color;
  final ShadThemeData theme;
  final ShadColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final int percent = (category.share * 100).round();

    return Semantics(
      label:
          '${category.name}, ${compactMoney(category.value)}, '
          '$percent percent of stock value',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(category.name, style: theme.bodyStrong)),
                  Text(compactMoney(category.value), style: theme.bodyStrong),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '$percent%',
                      textAlign: TextAlign.end,
                      style: theme.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              ShadProgress(
                value: category.share,
                color: color,
                backgroundColor: scheme.muted,
                minHeight: 6,
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                innerBorderRadius: const BorderRadius.all(Radius.circular(999)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
