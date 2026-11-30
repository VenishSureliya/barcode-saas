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

/// One continuous thread down the panel, newest at the top.
///
/// A vertical rule ties the entries together and the glyph says which way the
/// stock moved, so the feed reads as a sequence of events rather than a list of
/// unrelated rows.
class _ActivityRows extends StatelessWidget {
  const _ActivityRows({required this.entries});

  final List<ActivityEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < entries.length; i++)
          _ActivityRow(entry: entries[i], last: i == entries.length - 1),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.entry, required this.last});

  final ActivityEntry entry;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String direction = entry.inbound ? 'Stocked in' : 'Sold';
    // At 200 % text the right-hand column no longer fits beside the product,
    // so amount and time move under it instead of overflowing.
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget trailing = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        Text(entry.trailing, style: theme.figure),
        const SizedBox(height: 3),
        Text(entry.time, style: theme.tiny),
      ],
    );

    return Semantics(
      container: true,
      label:
          '$direction, ${entry.title}, ${entry.detail}, ${entry.trailing}, '
          '${entry.time}',
      child: ExcludeSemantics(
        child: Stack(
          children: <Widget>[
            if (!last)
              Positioned(
                left: 13,
                top: 0,
                bottom: 0,
                child: Container(width: 1, color: scheme.border),
              ),
            Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: entry.inbound ? scheme.secondary : scheme.muted,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      entry.inbound
                          ? LucideIcons.packageCheck
                          : LucideIcons.receipt,
                      size: 14,
                      color: entry.inbound
                          ? theme.link
                          : scheme.mutedForeground,
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  entry.title,
                                  maxLines: stacked ? 2 : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.bodyStrong,
                                ),
                              ),
                              if (!stacked) ...<Widget>[
                                const SizedBox(width: Space.sm),
                                trailing,
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entry.detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.tiny,
                          ),
                          if (stacked) ...<Widget>[
                            const SizedBox(height: Space.xs),
                            trailing,
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
