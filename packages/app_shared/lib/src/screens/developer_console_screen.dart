import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/account_dialog.dart';
import '../auth/session.dart';
import '../providers/app_providers.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_pressable.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/initials_avatar.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/skeleton.dart';

/// The developer's own interface, separate from every business.
///
/// It is not a screen with more power: it only lists what the platform already
/// holds and decides the one thing no owner may decide alone - whether an owner
/// may leave a business they share. Opening it is recorded by the database.
///
/// It lives at a dedicated route in the web build, and the shell never mixes it
/// with the business screens. [AuthGate] is the only way in, and it draws the
/// console for a platform admin alone; every call this screen makes checks the
/// same table in the database, so a bug here still reads nothing.
class DeveloperConsoleScreen extends ConsumerStatefulWidget {
  const DeveloperConsoleScreen({required this.session, super.key});

  final Session session;

  @override
  ConsumerState<DeveloperConsoleScreen> createState() =>
      _DeveloperConsoleScreenState();
}

class _DeveloperConsoleScreenState
    extends ConsumerState<DeveloperConsoleScreen> {
  /// Not a tab bar with icons: two plain words are clearer for an interface
  /// used rarely.
  bool _directory = true;

  Future<void> _decide(LeaveRequest request, bool approve) async {
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideLeave(request.id, approve: approve);
      ref.invalidate(developerLeaveQueueProvider);
      if (!mounted) return;
      showAppToast(
        context,
        title: approve ? 'Released' : 'Refused',
        description: approve
            ? '${request.memberName} left ${request.businessName}.'
            : '${request.memberName} stays in ${request.businessName}.',
      );
    } on TenancyFailure catch (failure) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The decision was not saved',
        description: failure.message,
        destructive: true,
      );
    }
  }

  void _close() {
    ref.read(developerConsoleProvider.notifier).close();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool wide = constraints.maxWidth >= 900;
            final bool hasBusiness = widget.session.hasBusiness;
            final Widget page = _directory
                ? const _DirectoryPage()
                : _LeavePage(onDecide: _decide);

            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _ConsoleHeader(
                    directory: _directory,
                    onChoose: (bool directory) =>
                        setState(() => _directory = directory),
                    onClose: hasBusiness ? _close : null,
                    onAccounts: () => showAccountDialog(context),
                  ),
                  Container(height: 1, color: theme.colorScheme.border),
                  Expanded(child: page),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _ConsoleRail(
                  directory: _directory,
                  onChoose: (bool directory) =>
                      setState(() => _directory = directory),
                  onClose: hasBusiness ? _close : null,
                  onAccounts: () => showAccountDialog(context),
                  session: widget.session,
                ),
                Container(width: 1, color: theme.colorScheme.border),
                Expanded(child: page),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The narrow layout: the two sections as a segmented control, the account
/// control, and - when there is a shop to go back to - the way out.
class _ConsoleHeader extends StatelessWidget {
  const _ConsoleHeader({
    required this.directory,
    required this.onChoose,
    required this.onClose,
    required this.onAccounts,
  });

  final bool directory;
  final ValueChanged<bool> onChoose;

  /// Null for a developer account with no business of its own: the console is
  /// its home, and switching accounts is the way out.
  final VoidCallback? onClose;
  final VoidCallback onAccounts;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: <Widget>[
                directory
                    ? ShadButton(
                        height: 48,
                        onPressed: () {},
                        child: const ButtonLabel('Businesses'),
                      )
                    : ShadButton.outline(
                        height: 48,
                        onPressed: () => onChoose(true),
                        child: const ButtonLabel('Businesses'),
                      ),
                directory
                    ? ShadButton.outline(
                        height: 48,
                        onPressed: () => onChoose(false),
                        child: const ButtonLabel('Leave requests'),
                      )
                    : ShadButton(
                        height: 48,
                        onPressed: () {},
                        child: const ButtonLabel('Leave requests'),
                      ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          _HeaderButton(
            label: 'Accounts',
            icon: LucideIcons.users,
            onTap: onAccounts,
          ),
          if (onClose case final VoidCallback onClose)
            _HeaderButton(
              label: 'Back to the app',
              icon: LucideIcons.arrowLeft,
              onTap: onClose,
            ),
        ],
      ),
    );
  }
}

/// A 48 px icon target that reads as its own button.
///
/// `ShadIconButton` paints the square but gives the screen reader an empty
/// child, so the label would sit on a separate node from the tap action. The
/// whole target is one [AppPressable] instead.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadColorScheme scheme = ShadTheme.of(context).colorScheme;

    return AppPressable(
      onTap: onTap,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Icon(icon, size: 17, color: scheme.foreground),
        );
      },
    );
  }
}

class _ConsoleRail extends StatelessWidget {
  const _ConsoleRail({
    required this.directory,
    required this.onChoose,
    required this.onClose,
    required this.onAccounts,
    required this.session,
  });

  final bool directory;
  final ValueChanged<bool> onChoose;
  final VoidCallback? onClose;
  final VoidCallback onAccounts;
  final Session session;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 248,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.all(Space.lg),
            child: BrandMark(subtitle: 'Developer console'),
          ),
          _RailButton(
            label: 'Businesses',
            icon: LucideIcons.building2,
            selected: directory,
            onTap: () => onChoose(true),
          ),
          _RailButton(
            label: 'Leave requests',
            icon: LucideIcons.logOut,
            selected: !directory,
            onTap: () => onChoose(false),
          ),
          const Spacer(),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          if (onClose case final VoidCallback onClose)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: _RailButton(
                label: 'Back to the app',
                icon: LucideIcons.arrowLeft,
                selected: false,
                onTap: onClose,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.sm,
              Space.md,
              Space.lg,
            ),
            child: _ConsoleAccountRow(session: session, onTap: onAccounts),
          ),
        ],
      ),
    );
  }
}

/// The bottom of the rail: who is signed in, and the way to another account.
///
/// Same anatomy as the business sidebar's account row, so the two rails end the
/// same way instead of one of them ending in a pair of boxed buttons.
class _ConsoleAccountRow extends StatelessWidget {
  const _ConsoleAccountRow({required this.session, required this.onTap});

  final Session session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: 'Switch account, ${session.account.email ?? 'signed in'}',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: Space.xs,
          ),
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Row(
            children: <Widget>[
              InitialsAvatar(initials: session.initials),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      session.account.email ?? 'Signed in',
                      style: theme.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('Switch account', style: theme.tiny),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 16,
                color: scheme.mutedForeground,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One section in the rail.
///
/// The whole row is the target, the 3 px rule is the selection cue and the
/// label starts at the same x on every row - the same anatomy as the business
/// rail. A rail where each button is as wide as its own words reads as a pile
/// of chips, not as navigation.
class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: label,
      selected: selected,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color foreground = selected
            ? scheme.secondaryForeground
            : state.hovered
            ? scheme.foreground
            : scheme.mutedForeground;

        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: 9,
          ),
          decoration: ShapeDecoration(
            color: selected
                ? scheme.secondary
                : state.hovered
                ? scheme.accent
                : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Row(
            children: <Widget>[
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: 3,
                height: 16,
                decoration: ShapeDecoration(
                  color: selected ? scheme.primary : const Color(0x00000000),
                  shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
                ),
              ),
              const SizedBox(width: Space.sm + 1),
              Icon(icon, size: 17, color: foreground),
              const SizedBox(width: Space.md - 2),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.body.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DirectoryPage extends ConsumerWidget {
  const _DirectoryPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<BusinessDirectoryEntry>> directory = ref.watch(
      developerDirectoryProvider,
    );

    return PageScaffold(
      eyebrow: 'Every business on the platform',
      title: 'Directory',
      subtitle:
          'Read-only. Opening this page is recorded against your account.',
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          leading: const Icon(LucideIcons.refreshCw, size: 15),
          onPressed: () => ref.invalidate(developerDirectoryProvider),
          child: const ButtonLabel('Refresh'),
        ),
      ],
      children: <Widget>[
        AsyncContent<List<BusinessDirectoryEntry>>(
          value: directory,
          height: 320,
          skeleton: const AppPanelSkeleton(
            child: _BusinessRowsSkeleton(rows: 3),
          ),
          onRetry: () => ref.invalidate(developerDirectoryProvider),
          builder: (List<BusinessDirectoryEntry> all) {
            if (all.isEmpty) {
              return const EmptyState(
                title: 'No businesses yet',
                body: 'The first owner to open one will appear here.',
                icon: LucideIcons.building2,
              );
            }
            return AppPanel(
              title: all.length == 1
                  ? '1 business'
                  : '${all.length} businesses',
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < all.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    _BusinessRow(entry: all[i]),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// A business: its name and people on the left, when it last sold and opened
/// on the right.
class _BusinessRowsSkeleton extends StatelessWidget {
  const _BusinessRowsSkeleton({this.rows = 3});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SkeletonLine(width: i.isEven ? 0.42 : 0.34, height: 12),
                      const SizedBox(height: 2),
                      const SkeletonLine(width: 0.52, height: 9),
                      const SkeletonLine(width: 0.64, height: 9),
                      const SkeletonLine(width: 0.46, height: 9),
                    ],
                  ),
                ),
                const SizedBox(width: Space.md),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    SkeletonBox(width: 84, height: 9),
                    SizedBox(height: 2),
                    SkeletonBox(width: 72, height: 9),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A leave request: who, from where and when, then the two decisions.
class _LeaveRowsSkeleton extends StatelessWidget {
  const _LeaveRowsSkeleton({this.rows = 2});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rows; i++) ...<Widget>[
          if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SkeletonLine(width: i.isEven ? 0.38 : 0.3, height: 12),
                const SizedBox(height: 2),
                const SkeletonLine(width: 0.68, height: 9),
                const SizedBox(height: Space.sm),
                const Row(
                  children: <Widget>[
                    SkeletonBox(width: 128, height: 48),
                    SizedBox(width: Space.sm),
                    SkeletonBox(width: 88, height: 48),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BusinessRow extends StatelessWidget {
  const _BusinessRow({required this.entry});

  final BusinessDirectoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String people =
        '${entry.ownerCount} '
        '${entry.ownerCount == 1 ? 'owner' : 'owners'}, '
        '${entry.employeeCount} '
        '${entry.employeeCount == 1 ? 'employee' : 'employees'}';
    final String outlets =
        '${entry.outletCount} '
        '${entry.outletCount == 1 ? 'outlet' : 'outlets'}';
    final String lastSale = entry.lastSaleAt == null
        ? 'no sales'
        : 'last sale ${DateFormat('d MMM yyyy').format(entry.lastSaleAt!)}';

    return Semantics(
      container: true,
      label: '${entry.name}, $people, $outlets, $lastSale',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.bodyStrong,
                          ),
                        ),
                        if (entry.isDeleted) ...<Widget>[
                          const SizedBox(width: Space.sm),
                          ShadBadge.secondary(child: const Text('Archived')),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text('$people · $outlets', style: theme.tiny),
                    Text(
                      'Owners: ${entry.ownerNames}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.tiny,
                    ),
                    Text('Outlets: ${entry.outletNames}', style: theme.tiny),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(lastSale, style: theme.tiny),
                  Text(
                    'opened ${DateFormat('d MMM yyyy').format(entry.createdAt)}',
                    style: theme.tiny,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LeavePage extends ConsumerWidget {
  const _LeavePage({required this.onDecide});

  final Future<void> Function(LeaveRequest request, bool approve) onDecide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LeaveRequest>> queue = ref.watch(
      developerLeaveQueueProvider,
    );

    return PageScaffold(
      eyebrow: 'The only decision owners cannot make',
      title: 'Leave requests',
      subtitle:
          'With two or more owners nobody may leave alone. Refusing keeps the '
          'business as it is; approving removes that one owner.',
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          leading: const Icon(LucideIcons.refreshCw, size: 15),
          onPressed: () => ref.invalidate(developerLeaveQueueProvider),
          child: const ButtonLabel('Refresh'),
        ),
      ],
      children: <Widget>[
        AsyncContent<List<LeaveRequest>>(
          value: queue,
          height: 220,
          skeleton: const AppPanelSkeleton(child: _LeaveRowsSkeleton(rows: 2)),
          onRetry: () => ref.invalidate(developerLeaveQueueProvider),
          builder: (List<LeaveRequest> all) {
            if (all.isEmpty) {
              return const EmptyState(
                title: 'Nothing waiting',
                body: 'No owner has asked to leave a business.',
                icon: LucideIcons.inbox,
              );
            }
            return AppPanel(
              title: all.length == 1 ? '1 request' : '${all.length} requests',
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < all.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    _LeaveRow(request: all[i], onDecide: onDecide),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LeaveRow extends StatelessWidget {
  const _LeaveRow({required this.request, required this.onDecide});

  final LeaveRequest request;
  final Future<void> Function(LeaveRequest request, bool approve) onDecide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(request.memberName, style: theme.bodyStrong),
          Text(
            'from ${request.businessName} · asked '
            '${DateFormat('d MMM, HH:mm').format(request.requestedAt)}',
            style: theme.tiny,
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: <Widget>[
              ShadButton(
                height: 48,
                onPressed: () => onDecide(request, true),
                child: const ButtonLabel('Let them leave'),
              ),
              ShadButton.outline(
                height: 48,
                onPressed: () => onDecide(request, false),
                child: const ButtonLabel('Refuse'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
