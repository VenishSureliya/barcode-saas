import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../providers/app_providers.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../update/update_dialog.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/dialog_close_button.dart';
import '../widgets/ui/initials_avatar.dart';
import 'auth_providers.dart';
import 'session.dart';

/// Who you are, which business you are in, and the things that belong to the
/// account rather than to a screen: the update check and signing out.
///
/// Invite keys are generated on the Team screen, where the people who will use
/// them are listed, instead of being hidden behind the avatar.
Future<void> showAccountDialog(BuildContext context) => showShadDialog<void>(
  context: context,
  builder: (BuildContext context) => const _AccountDialog(),
);

class _AccountDialog extends ConsumerWidget {
  const _AccountDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Session? session = ref.watch(sessionProvider).value;
    final Membership? member = ref.watch(currentMembershipProvider);
    if (session == null || member == null) return const SizedBox.shrink();

    final bool developer =
        ref.watch(amIPlatformAdminProvider).value ?? false;

    return ShadDialog(
      title: Semantics(header: true, child: const Text('Your account')),
      description: Text(member.businessName),
      constraints: const BoxConstraints(maxWidth: 380),
      closeIcon: const DialogCloseButton(),
      closeIconPosition: ShadPosition.directional(
        top: 8,
        end: 8,
        textDirection: Directionality.of(context),
      ),
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () async {
            Navigator.of(context).pop();
            await ref.read(authRepositoryProvider).signOut();
          },
          child: const ButtonLabel('Sign out'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              InitialsAvatar(initials: session.initials, size: 38),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      session.fullName,
                      style: theme.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      session.account.email ?? member.role.label,
                      style: theme.tiny,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: <Widget>[
              ShadBadge.secondary(child: Text(member.role.label)),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  member.businessName,
                  style: theme.muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (session.memberships.length > 1) ...<Widget>[
            const SizedBox(height: Space.sm),
            Text(
              'You belong to ${session.memberships.length} businesses. Switch '
              'from the business name in the top bar.',
              style: theme.tiny,
            ),
          ],
          if (developer) ...<Widget>[
            const SizedBox(height: Space.lg),
            const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            const SizedBox(height: Space.lg),
            ShadButton.outline(
              height: 48,
              leading: const Icon(LucideIcons.terminal, size: 15),
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(developerConsoleProvider.notifier).open();
              },
              child: const ButtonLabel('Developer console'),
            ),
          ],
          const UpdateSection(),
        ],
      ),
    );
  }
}
