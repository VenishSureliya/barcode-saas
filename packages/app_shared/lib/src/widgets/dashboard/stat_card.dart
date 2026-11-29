import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../demo/demo_data.dart';
import '../../theme/app_theme.dart';

/// One headline metric: label, value, movement and a one-line context.
///
/// On phone-width cards the context line is dropped rather than truncated, so
/// the number and its movement stay legible. The whole card is one semantics
/// node, because four separate fragments are harder to follow than a sentence.
class StatCard extends StatelessWidget {
  const StatCard(this.kpi, {super.key});

  final Kpi kpi;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final Color tint = kpi.alert ? theme.dangerText : scheme.mutedForeground;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Below 200 logical pixels the hint is dropped rather than squeezed;
        // the metric and its movement always stay legible.
        final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
        final bool roomForHint = constraints.maxWidth >= 200 && !largeText;

        return Semantics(
          container: true,
          label: '${kpi.label}, ${kpi.value}, ${kpi.delta}, ${kpi.hint}',
          child: ExcludeSemantics(
            child: ShadCard(
              padding: const EdgeInsets.all(18),
              rowMainAxisSize: MainAxisSize.max,
              columnCrossAxisAlignment: CrossAxisAlignment.stretch,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: ConstrainedBox(
                          // Reserve two lines so every card in a row lines up.
                          // At large text the label may take the height it
                          // needs instead of being clipped.
                          constraints: BoxConstraints(
                            minHeight: largeText ? 0 : 34,
                          ),
                          child: Text(
                            kpi.label,
                            style: theme.muted,
                            maxLines: largeText ? 3 : 2,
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
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(kpi.value, style: theme.metric, maxLines: 1),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: kpi.alert
                            ? ShadBadge.destructive(child: Text(kpi.delta))
                            : ShadBadge.secondary(child: Text(kpi.delta)),
                      ),
                      if (roomForHint)
                        Text(
                          kpi.hint,
                          style: theme.tiny,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
