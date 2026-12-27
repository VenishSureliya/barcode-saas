import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/session.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_dialog.dart';
import '../ui/app_pressable.dart';

/// The business in view, as a control.
///
/// One login may hold a place in several businesses, so the name under the
/// wordmark is the place a tenant is chosen: a tap opens the list, and choosing
/// one swaps what the whole app is reading from. It sits in the rail rather than
/// in the top bar, which now carries the page's name instead.
class BusinessNameButton extends ConsumerWidget {
  const BusinessNameButton({
    required this.session,
    required this.current,
    super.key,
  });

  final Session session;
  final Membership current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: () =>
          showBusinessDialog(context, session: session, current: current),
      label: session.memberships.length > 1
          ? 'Business, ${current.businessName}. Switch business'
          : 'Business, ${current.businessName}',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  current.businessName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.tiny.copyWith(
                    color: state.hovered ? scheme.foreground : null,
                  ),
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(
                LucideIcons.chevronsUpDown,
                size: 13,
                color: state.hovered
                    ? scheme.foreground
                    : scheme.mutedForeground,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The list of businesses this login can work in.
Future<void> showBusinessDialog(
  BuildContext context, {
  required Session session,
  required Membership current,
}) {
  return showAppDialog<void>(
    context: context,
    builder: (BuildContext context) => AppDialog(
      title: Semantics(header: true, child: const Text('Your businesses')),
      description: const Text('Choose where you want to work.'),
      maxWidth: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final Membership membership in session.memberships)
            _BusinessRow(
              membership: membership,
              selected: membership.businessId == current.businessId,
            ),
        ],
      ),
    ),
  );
}

class _BusinessRow extends ConsumerWidget {
  const _BusinessRow({required this.membership, required this.selected});

  final Membership membership;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: () {
        ref
            .read(selectedBusinessProvider.notifier)
            .select(membership.businessId);
        Navigator.of(context).pop();
      },
      label: '${membership.businessName}, ${membership.role.label}',
      selected: selected,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.only(bottom: Space.sm),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.sm,
          ),
          decoration: ShapeDecoration(
            color: selected
                ? scheme.secondary
                : state.hovered
                ? scheme.accent
                : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : scheme.border,
              width: state.focused ? 2 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      membership.businessName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodyStrong,
                    ),
                    Text(membership.role.label, style: theme.tiny),
                  ],
                ),
              ),
              if (selected)
                Icon(LucideIcons.check, size: 16, color: scheme.primary),
            ],
          ),
        );
      },
    );
  }
}
