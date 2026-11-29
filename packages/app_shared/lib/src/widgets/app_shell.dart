import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/account_dialog.dart';
import '../auth/session.dart';
import '../providers/app_providers.dart';
import '../screens/dashboard_screen.dart';
import '../theme/app_theme.dart';
import '../update/version_chip.dart';
import 'brand_mark.dart';

class _NavItem {
  const _NavItem(this.label, this.icon);

  final String label;
  final IconData icon;
}

const List<_NavItem> _nav = <_NavItem>[
  _NavItem('Dashboard', LucideIcons.layoutDashboard),
  _NavItem('Inventory', LucideIcons.boxes),
  _NavItem('Sales', LucideIcons.shoppingCart),
  _NavItem('Suppliers', LucideIcons.truck),
  _NavItem('Reports', LucideIcons.chartColumn),
];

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

  void _select(int index) => setState(() => _selected = index);

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= _railBreakpoint;
            final Widget body = _selected == 0
                ? const DashboardScreen()
                : _ComingSoon(
                    title: _nav[_selected].label,
                    onBack: () => _select(0),
                  );

            if (wide) {
              return Row(
                children: <Widget>[
                  _Sidebar(
                    selected: _selected,
                    onSelect: _select,
                    member: widget.member,
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        _TopBar(member: widget.member),
                        Expanded(child: body),
                      ],
                    ),
                  ),
                ],
              );
            }

            return Column(
              children: <Widget>[
                _TopBar(compact: true, member: widget.member),
                Expanded(child: body),
                _BottomBar(selected: _selected, onSelect: _select),
              ],
            );
          },
        ),
      ),
    );
  }
}

// --- desktop rail -----------------------------------------------------------

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selected,
    required this.onSelect,
    required this.member,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final Membership member;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        border: Border(right: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: BrandMark(
              subtitle: member.orgName,
              footer: const VersionChip(),
            ),
          ),
          for (int i = 0; i < _nav.length; i++)
            _NavButton(
              item: _nav[i],
              active: selected == i,
              onTap: () => onSelect(i),
            ),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.lg),
            child: _PlanCard(),
          ),
          const SizedBox(height: Space.lg),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: _UserRow(member: member),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatefulWidget {
  const _NavButton({
    required this.item,
    required this.active,
    required this.onTap,
  });

  final _NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final Color foreground = widget.active
        ? scheme.secondaryForeground
        : _hovered
        ? scheme.foreground
        : scheme.mutedForeground;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            color: widget.active
                ? scheme.secondary
                : _hovered
                ? scheme.accent
                : null,
            borderRadius: theme.radius,
          ),
          child: Row(
            children: <Widget>[
              Icon(widget.item.icon, size: 17, color: foreground),
              const SizedBox(width: Space.md - 2),
              Text(
                widget.item.label,
                style: theme.body.copyWith(
                  color: foreground,
                  fontWeight: widget.active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: theme.radius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text('Free plan', style: theme.bodyStrong)),
              Text('82%', style: theme.tiny),
            ],
          ),
          const SizedBox(height: Space.sm),
          ShadProgress(value: 0.82, minHeight: 6),
          const SizedBox(height: Space.xs + 2),
          Text('410 of 500 SKUs used', style: theme.tiny),
          const SizedBox(height: Space.md - 2),
          ShadButton.outline(
            size: ShadButtonSize.sm,
            width: double.infinity,
            onPressed: () {},
            child: const Text('Upgrade'),
          ),
        ],
      ),
    );
  }
}

class _UserRow extends StatelessWidget {
  const _UserRow({required this.member});

  final Membership member;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showAccountDialog(context),
      child: Row(
        children: <Widget>[
          ShadAvatar(
            null,
            size: const Size(32, 32),
            placeholder: Text(
              member.initials,
              style: theme.tiny.copyWith(
                color: scheme.secondaryForeground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: Space.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  member.fullName,
                  style: theme.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(member.role.label, style: theme.tiny),
              ],
            ),
          ),
          const SizedBox(width: Space.xs),
          Icon(
            LucideIcons.moreHorizontal,
            size: 16,
            color: scheme.mutedForeground,
          ),
        ],
      ),
    );
  }
}

// --- top and bottom bars ----------------------------------------------------

class _TopBar extends ConsumerWidget {
  const _TopBar({this.compact = false, required this.member});

  final bool compact;
  final Membership member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = ref.watch(darkModeProvider);

    final Widget themeToggle = ShadIconButton.ghost(
      icon: Icon(
        dark ? LucideIcons.sun : LucideIcons.moon,
        size: 17,
        color: scheme.mutedForeground,
      ),
      onPressed: () => ref.read(darkModeProvider.notifier).toggle(),
    );

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
      decoration: BoxDecoration(
        color: scheme.background,
        border: Border(bottom: BorderSide(color: scheme.border)),
      ),
      child: Row(
        children: <Widget>[
          if (compact) ...<Widget>[
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                LucideIcons.boxes,
                size: 15,
                color: scheme.primaryForeground,
              ),
            ),
            const SizedBox(width: Space.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Stockly',
                    style: theme.textTheme.large.copyWith(
                      color: theme.fg,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                  const VersionChip(),
                ],
              ),
            ),
          ] else
            SizedBox(
              width: 300,
              child: ShadInput(
                leading: Icon(
                  LucideIcons.search,
                  size: 15,
                  color: scheme.mutedForeground,
                ),
                placeholder: const Text('Search products, SKUs...'),
              ),
            ),
          const Spacer(),
          if (compact)
            ShadIconButton.ghost(
              icon: Icon(
                LucideIcons.search,
                size: 17,
                color: scheme.mutedForeground,
              ),
              onPressed: () {},
            ),
          themeToggle,
          if (!compact)
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                ShadIconButton.ghost(
                  icon: Icon(
                    LucideIcons.bell,
                    size: 17,
                    color: scheme.mutedForeground,
                  ),
                  onPressed: () {},
                ),
                Positioned(
                  top: 9,
                  right: 9,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: scheme.destructive,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.background, width: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(width: Space.sm),
          // On a phone the header is the only door: the bell had nothing
          // behind it, the avatar opens the account sheet, where updates and
          // sign-out live.
          GestureDetector(
            onTap: () => showAccountDialog(context),
            child: ShadAvatar(
              null,
              size: const Size(30, 30),
              placeholder: Text(
                member.initials,
                style: theme.tiny.copyWith(
                  color: scheme.secondaryForeground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      decoration: BoxDecoration(
        color: scheme.background,
        border: Border(top: BorderSide(color: scheme.border)),
      ),
      child: Row(
        children: <Widget>[
          for (int i = 0; i < _nav.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onSelect(i),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xs),
                  child: Column(
                    children: <Widget>[
                      Icon(
                        _nav[i].icon,
                        size: 19,
                        color: selected == i
                            ? scheme.foreground
                            : scheme.mutedForeground,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _nav[i].label,
                        style: theme.tiny.copyWith(
                          fontSize: 10,
                          color: selected == i
                              ? scheme.foreground
                              : scheme.mutedForeground,
                          fontWeight: selected == i
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// --- placeholder for the not-built sections ---------------------------------

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.onBack});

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
            Text(title, style: theme.cardTitle),
            const SizedBox(height: Space.xs),
            Text('This section is not part of the demo.', style: theme.muted),
            const SizedBox(height: Space.lg),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: onBack,
              child: const Text('Back to dashboard'),
            ),
          ],
        ),
      ),
    );
  }
}
