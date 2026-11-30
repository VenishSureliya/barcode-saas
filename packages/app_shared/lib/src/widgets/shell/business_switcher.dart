import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../auth/session.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/dialog_close_button.dart';

/// The business in view, and the list of the others.
///
/// One login may hold a place in several businesses, so the name here is a
/// control rather than a subtitle: a single tap swaps the tenant the whole app
/// is reading from. With one business it is still drawn, because it tells the
/// person which business they are in.
class BusinessSwitcher extends ConsumerWidget {
  const BusinessSwitcher({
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
    final bool multiple = session.memberships.length > 1;

    return AppPressable(
      onTap: () => _open(context, ref),
      label: multiple
          ? 'Business, ${current.businessName}. Switch business'
          : 'Business, ${current.businessName}',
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
          decoration: BoxDecoration(
            color: state.hovered ? scheme.accent : null,
            borderRadius: theme.radius,
            border: Border.all(
              color: state.focused ? scheme.ring : const Color(0x00000000),
              width: 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                LucideIcons.store,
                size: 15,
                color: scheme.mutedForeground,
              ),
              const SizedBox(width: Space.sm),
              Flexible(
                child: Text(
                  current.businessName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
              ),
              if (multiple) ...<Widget>[
                const SizedBox(width: Space.xs),
                Icon(
                  LucideIcons.chevronsUpDown,
                  size: 15,
                  color: scheme.mutedForeground,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => ShadDialog(
        title: Semantics(header: true, child: const Text('Your businesses')),
        description: const Text('Choose where you want to work.'),
        constraints: const BoxConstraints(maxWidth: 420),
        closeIcon: const DialogCloseButton(),
        closeIconPosition: ShadPosition.directional(
          top: 8,
          end: 8,
          textDirection: Directionality.of(context),
        ),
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
          decoration: BoxDecoration(
            color: selected
                ? scheme.secondary
                : state.hovered
                ? scheme.accent
                : null,
            borderRadius: theme.radius,
            border: Border.all(color: scheme.border),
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
