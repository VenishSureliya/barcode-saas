import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/account_dialog.dart';
import '../../auth/session.dart';
import '../../providers/app_providers.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/initials_avatar.dart';
import 'business_switcher.dart';

/// The app bar. It carries the two pieces of context that are true for every
/// screen - which business, and who you are - plus the approvals counter.
class TopBar extends ConsumerWidget {
  const TopBar({
    this.compact = false,
    required this.session,
    required this.member,
    required this.onOpenApprovals,
    super.key,
  });

  final bool compact;
  final Session session;
  final Membership member;

  /// Owners are told where their two queues live; on a phone this is the only
  /// way to reach them without a tab of their own.
  final VoidCallback onOpenApprovals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = ref.watch(darkModeProvider);
    final int waiting = ref.watch(pendingApprovalsProvider);
    final bool owner = member.role == BusinessRole.owner;

    void toggleTheme() => ref.read(darkModeProvider.notifier).toggle();

    return Container(
      decoration: BoxDecoration(
        color: scheme.background,
        border: Border(bottom: BorderSide(color: scheme.border)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.sm,
      ),
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        children: <Widget>[
          if (compact) ...<Widget>[
            const _CompactBrand(),
            const SizedBox(width: Space.sm),
          ],
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: BusinessSwitcher(session: session, current: member),
            ),
          ),
          _IconAction(
            label: dark ? 'Switch to light theme' : 'Switch to dark theme',
            icon: dark ? LucideIcons.sun : LucideIcons.moon,
            color: scheme.mutedForeground,
            onPressed: toggleTheme,
          ),
          if (owner)
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                _IconAction(
                  label: waiting == 1
                      ? 'Approvals, 1 waiting'
                      : 'Approvals, $waiting waiting',
                  icon: LucideIcons.bell,
                  color: scheme.mutedForeground,
                  onPressed: onOpenApprovals,
                ),
                if (waiting > 0)
                  Positioned(
                    top: 11,
                    right: 11,
                    child: ExcludeSemantics(
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: scheme.destructive,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: scheme.background,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(width: Space.xs),
          AppPressable(
            onTap: () => showAccountDialog(context),
            label: 'Account, ${session.fullName}',
            excludeSemantics: true,
            builder: (BuildContext context, PressableState state) {
              return AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: state.hovered ? scheme.accent : null,
                  border: Border.all(
                    color: state.focused
                        ? scheme.ring
                        : const Color(0x00000000),
                    width: 2,
                  ),
                ),
                child: InitialsAvatar(initials: session.initials, size: 30),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompactBrand extends StatelessWidget {
  const _CompactBrand();

  /// On a phone the top bar is context, not branding: which business, who you
  /// are, what is waiting. The wordmark and the version chip live in the
  /// sidebar and in the account dialog, where there is room for them.
  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        LucideIcons.boxes,
        size: 16,
        color: scheme.primaryForeground,
      ),
    );
  }
}

/// An icon-only control with a screen-reader name and a 48 px target.
class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        label: label,
        child: ShadIconButton.ghost(
          width: 48,
          height: 48,
          icon: Icon(icon, size: 17, color: color),
          onPressed: onPressed,
        ),
      ),
    );
  }
}
