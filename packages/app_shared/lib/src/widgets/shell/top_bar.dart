import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/account_dialog.dart';
import '../../auth/session.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../../update/version_chip.dart';
import '../ui/app_pressable.dart';
import '../ui/initials_avatar.dart';

/// The app bar. Desktop carries search and notifications; the phone build
/// keeps the brand, the version chip and the two controls that matter.
class TopBar extends ConsumerWidget {
  const TopBar({this.compact = false, required this.member, super.key});

  final bool compact;
  final Membership member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool dark = ref.watch(darkModeProvider);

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
          if (compact)
            const Flexible(child: _CompactBrand())
          else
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
            _IconAction(
              label: 'Search',
              icon: LucideIcons.search,
              color: scheme.mutedForeground,
              onPressed: () {},
            ),
          _IconAction(
            label: dark ? 'Switch to light theme' : 'Switch to dark theme',
            icon: dark ? LucideIcons.sun : LucideIcons.moon,
            color: scheme.mutedForeground,
            onPressed: toggleTheme,
          ),
          if (!compact)
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                _IconAction(
                  label: 'Notifications',
                  icon: LucideIcons.bell,
                  color: scheme.mutedForeground,
                  onPressed: () {},
                ),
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
          // On a phone the header is the only door: the bell had nothing
          // behind it, the avatar opens the account sheet, where updates and
          // sign-out live.
          AppPressable(
            onTap: () => showAccountDialog(context),
            label: 'Account, ${member.fullName}',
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
                child: InitialsAvatar(initials: member.initials, size: 30),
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

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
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
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Stockly',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
      ],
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
