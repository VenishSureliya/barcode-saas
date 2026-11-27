import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';

/// Material-free page frame: background, header and safe areas.
///
/// shadcn has no scaffold, so this is the one place that owns page structure.
/// Every screen composes it and nothing else needs to know about insets.
class AppShell extends StatelessWidget {
  const AppShell({
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
    super.key,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.xl,
                vertical: Space.lg,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text(title, style: theme.textTheme.large)),
                  ...actions,
                ],
              ),
            ),
            const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
