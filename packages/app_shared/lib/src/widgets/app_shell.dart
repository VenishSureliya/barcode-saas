import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../screens/dashboard_screen.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'shell/bottom_bar.dart';
import 'shell/nav_destination.dart';
import 'shell/sidebar.dart';
import 'shell/top_bar.dart';
import 'ui/button_label.dart';

/// The app frame: brand rail on desktop, top bar + bottom tabs on phones.
///
/// It owns only navigation state. Screens stay unaware of the frame, so the
/// same `DashboardScreen` renders in both layouts.
class AppShell extends StatefulWidget {
  const AppShell({required this.member, super.key});

  /// The signed-in employee. The frame shows their shop and name; the screens
  /// below it read data through providers.
  final Membership member;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const double _railBreakpoint = 1024;
  int _selected = 0;

  void _select(int index) {
    if (index == _selected) return;
    setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= _railBreakpoint;
            final Widget body = _Body(
              selected: _selected,
              onBack: () => _select(0),
            );

            if (wide) {
              return Row(
                children: <Widget>[
                  Sidebar(
                    selected: _selected,
                    onSelect: _select,
                    member: widget.member,
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        TopBar(member: widget.member),
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: <Widget>[
                TopBar(compact: true, member: widget.member),
                Expanded(child: body),
                BottomBar(selected: _selected, onSelect: _select),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Cross-fades between destinations instead of swapping the whole page.
///
/// A fade plus 8 px of travel keeps the change noticeable without sliding the
/// body sideways on every tab tap.
class _Body extends StatelessWidget {
  const _Body({required this.selected, required this.onBack});

  final int selected;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final Duration duration = Motion.of(context, Motion.base);

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Motion.emphasized,
      switchOutCurve: Motion.standard,
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.008),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: selected == 0
          ? const DashboardScreen(key: ValueKey<int>(0))
          : _ComingSoon(
              key: ValueKey<int>(selected),
              title: appDestinations[selected].label,
              onBack: onBack,
            ),
    );
  }
}

// --- placeholder for the not-built sections ---------------------------------

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.onBack, super.key});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              LucideIcons.construction,
              size: 28,
              color: theme.colorScheme.mutedForeground,
            ),
            const SizedBox(height: Space.md),
            Semantics(header: true, child: Text(title, style: theme.cardTitle)),
            const SizedBox(height: Space.xs),
            Text('This section is not part of the demo.', style: theme.muted),
            const SizedBox(height: Space.lg),
            ShadButton.outline(
              height: 48,
              onPressed: onBack,
              child: const ButtonLabel('Back to dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
