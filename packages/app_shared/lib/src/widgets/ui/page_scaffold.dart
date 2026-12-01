import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// The frame every screen page shares: one scroll view, one width cap, one
/// heading, and any actions beside it.
///
/// The heading is drawn once here rather than in each screen, so the title
/// scale and the gap to the content cannot drift between sections.
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    required this.title,
    required this.children,
    this.subtitle,
    this.eyebrow,
    this.actions = const <Widget>[],
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;

        final Widget heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (eyebrow case final String text) ...<Widget>[
              Text(text, style: theme.eyebrow),
              const SizedBox(height: Space.sm),
            ],
            Semantics(header: true, child: Text(title, style: theme.pageTitle)),
            if (subtitle case final String text) ...<Widget>[
              const SizedBox(height: Space.xs),
              Text(text, style: theme.muted),
            ],
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.all(wide ? 28 : Space.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (actions.isEmpty)
                    heading
                  else if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Expanded(child: heading),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            for (
                              int i = 0;
                              i < actions.length;
                              i++
                            ) ...<Widget>[
                              if (i > 0) const SizedBox(width: Space.sm),
                              actions[i],
                            ],
                          ],
                        ),
                      ],
                    )
                  else ...<Widget>[
                    heading,
                    const SizedBox(height: Space.md),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: actions,
                    ),
                  ],
                  SizedBox(height: wide ? Space.xl : Space.lg),
                  ...children,
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
