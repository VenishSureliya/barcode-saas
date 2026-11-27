import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// Stock split by category, with a share bar per row.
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(categories[i].name, style: theme.bodyStrong),
                    ),
                    Text(
                      compactMoney(categories[i].value),
                      style: theme.bodyStrong,
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${(categories[i].share * 100).round()}%',
                        textAlign: TextAlign.end,
                        style: theme.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ShadProgress(
                  value: categories[i].share,
                  color: palette[i],
                  backgroundColor: scheme.muted,
                  minHeight: 6,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
