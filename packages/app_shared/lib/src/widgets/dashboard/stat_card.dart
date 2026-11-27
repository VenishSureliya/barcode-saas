import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// One headline metric: label, value, movement and a one-line context.
///
/// On phone-width cards the context line is dropped rather than truncated, so
/// the number and its movement stay legible.
class StatCard extends StatelessWidget {
  const StatCard(this.kpi, {super.key});

  final Kpi kpi;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final Color tint = kpi.alert ? scheme.destructive : scheme.mutedForeground;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool roomForHint = constraints.maxWidth >= 200;

        return ShadCard(
          padding: const EdgeInsets.all(18),
          rowMainAxisSize: MainAxisSize.max,
          columnCrossAxisAlignment: CrossAxisAlignment.stretch,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      // Reserve two lines on phones so every card in a row is
                      // the same height even when one label wraps.
                      height: roomForHint ? null : 34,
                      child: Text(
                        kpi.label,
                        style: theme.muted,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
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
                    child: Icon(kpi.icon, size: 16, color: tint),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(kpi.value, style: theme.metric),
              const SizedBox(height: Space.sm),
              Row(
                children: <Widget>[
                  if (kpi.alert)
                    ShadBadge.destructive(child: Text(kpi.delta))
                  else
                    ShadBadge.secondary(child: Text(kpi.delta)),
                  if (roomForHint) ...<Widget>[
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        kpi.hint,
                        style: theme.tiny,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
