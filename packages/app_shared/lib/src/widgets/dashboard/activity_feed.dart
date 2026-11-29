import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';
import '../ui/button_label.dart';

/// Recently sold and recently stocked, behind a tab switch.
class ActivityFeed extends StatefulWidget {
  const ActivityFeed({super.key});

  @override
  State<ActivityFeed> createState() => _ActivityFeedState();
}

class _ActivityFeedState extends State<ActivityFeed> {
  late final ShadTabsController<int> _controller = ShadTabsController<int>(
    value: 0,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ShadTabs<int>(
      controller: _controller,
      tabs: <ShadTab<int>>[
        const ShadTab<int>(
          value: 0,
          height: 48,
          content: _ActivityRows(entries: recentlySold),
          child: ButtonLabel('Sold'),
        ),
        const ShadTab<int>(
          value: 1,
          height: 48,
          content: _ActivityRows(entries: recentlyStocked),
          child: ButtonLabel('Stocked'),
        ),
      ],
    );
  }
}

class _ActivityRows extends StatelessWidget {
  const _ActivityRows({required this.entries});

  final List<ActivityEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0)
            const ShadSeparator.horizontal(
              margin: EdgeInsets.symmetric(vertical: 2),
            ),
          _ActivityRow(entry: entries[i]),
        ],
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry});

  final ActivityEntry entry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String direction = entry.inbound ? 'Stocked in' : 'Sold';
    // At 200 % text the right-hand column no longer fits beside the product,
    // so amount and time move under it instead of overflowing.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    return Semantics(
      container: true,
      label:
          '$direction, ${entry.title}, ${entry.detail}, ${entry.trailing}, '
          '${entry.time}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.muted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  entry.inbound
                      ? LucideIcons.packageCheck
                      : LucideIcons.receipt,
                  size: 15,
                  color: scheme.mutedForeground,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.title,
                      style: theme.bodyStrong,
                      maxLines: stacked ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.detail,
                      style: theme.tiny,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (stacked) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        '${entry.trailing} · ${entry.time}',
                        style: theme.tiny,
                      ),
                    ],
                  ],
                ),
              ),
              if (!stacked) ...<Widget>[
                const SizedBox(width: Space.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(entry.trailing, style: theme.bodyStrong),
                    const SizedBox(height: 2),
                    Text(entry.time, style: theme.tiny),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
