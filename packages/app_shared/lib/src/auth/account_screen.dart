import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../providers/app_providers.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../update/update_dialog.dart';
import '../update/update_service.dart';
import '../widgets/shell/business_switcher.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_pressable.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/initials_avatar.dart';
import '../widgets/ui/page_scaffold.dart';
import 'linked_accounts.dart';
import 'session.dart';

/// Pushes the account page over the whole app from contexts that have no
/// business shell - onboarding and the developer console.
Future<void> openAccountPage(BuildContext context) {
  return Navigator.of(context)
      .push<void>(appPageRoute<void>(const _StandaloneAccountPage()));
}

class _StandaloneAccountPage extends StatelessWidget {
  const _StandaloneAccountPage();

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(child: const AccountScreen()),
    );
  }
}

/// The accounts signed in on this device, appearance, and the things that
/// belong to the account rather than to a screen: the update check, the console
/// and signing out.
///
/// This used to be a dialog; it is now a full page reached from the account
/// button in the top bar and from the rail's account row.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _busy = false;

  Future<void> _switch(LinkedAccount account) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(linkedAccountsProvider.notifier).activate(account);
      if (mounted) goBack(context);
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Not switched',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(linkedAccountsProvider.notifier).signOutCurrent();
      if (mounted) goBack(context);
    } on Object {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Still signed in',
        description: 'The device could not forget this account. Try again.',
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _add() {
    ref.read(addAccountProvider.notifier).start();
  }

  void _openConsole() {
    ref.read(developerConsoleProvider.notifier).open();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Session? session = ref.watch(sessionProvider).value;
    if (session == null) return const SizedBox.shrink();

    final Membership? member = ref.watch(currentMembershipProvider);
    final bool developer = ref.watch(amIPlatformAdminProvider).value ?? false;
    final List<LinkedAccount> accounts =
        ref.watch(linkedAccountsProvider).value ?? const <LinkedAccount>[];
    final String activeId = session.account.id;
    final bool dark = ref.watch(darkModeProvider);
    final bool updater =
        ref.watch(updateStatusProvider).phase != UpdatePhase.unsupported;

    final String activeSubtitle = member != null
        ? '${member.role.label} · ${member.businessName}'
        : developer
        ? 'Platform developer'
        : 'No business yet';

    return PageScaffold(
      leading: const AppBackButton(),
      children: <Widget>[
        AppPanel(
          title: 'Accounts',
          subtitle: accounts.length > 1
              ? 'Switching keeps every account signed in on this device.'
              : 'Signed in on this device.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (accounts.isEmpty)
                _AccountTile(
                  email: session.account.email ?? 'Signed in',
                  initials: session.initials,
                  subtitle: activeSubtitle,
                  active: true,
                )
              else
                for (final LinkedAccount account in accounts)
                  _AccountTile(
                    email: account.label,
                    initials: account.initials,
                    subtitle: account.userId == activeId
                        ? activeSubtitle
                        : 'Tap to switch',
                    active: account.userId == activeId,
                    onTap: account.userId == activeId || _busy
                        ? null
                        : () => _switch(account),
                  ),
              const SizedBox(height: Space.xs),
              if (member != null && session.memberships.length > 1)
                _ActionTile(
                  icon: LucideIcons.arrowRightLeft,
                  label: 'Switch business',
                  onTap: _busy
                      ? null
                      : () => showBusinessDialog(
                          context,
                          session: session,
                          current: member,
                        ),
                ),
              _ActionTile(
                icon: LucideIcons.plus,
                label: 'Add another account',
                onTap: _busy ? null : _add,
              ),
              if (developer)
                _ActionTile(
                  icon: LucideIcons.terminal,
                  label: 'Developer console',
                  onTap: _busy ? null : _openConsole,
                ),
              if (accounts.length > 1) ...<Widget>[
                const SizedBox(height: Space.xs),
                Text(
                  'Signing out here leaves the other accounts signed in. Switch '
                  'to an account you want to remove first.',
                  style: theme.tiny,
                ),
              ],
              const SizedBox(height: Space.lg),
              ShadButton.outline(
                height: 48,
                enabled: !_busy,
                onPressed: _busy ? null : _signOut,
                child: ButtonLabel(
                  accounts.length > 1 ? 'Sign out of this account' : 'Sign out',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Appearance',
          subtitle: 'Light is the default; dark is opt-in.',
          child: ChoiceChips<bool>(
            values: const <bool>[false, true],
            selected: dark,
            labelOf: (bool value) => value ? 'Dark' : 'Light',
            onChoose: (bool value) =>
                ref.read(darkModeProvider.notifier).set(value),
          ),
        ),
        if (updater) ...<Widget>[
          const SizedBox(height: Space.lg),
          const AppPanel(title: 'App update', child: UpdateCard()),
        ],
      ],
    );
  }
}

/// One account: a letter avatar, the email, and what it is in the app.
class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.email,
    required this.initials,
    required this.subtitle,
    required this.active,
    this.onTap,
  });

  final String email;
  final String initials;
  final String? subtitle;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.sm,
      ),
      child: Row(
        children: <Widget>[
          InitialsAvatar(initials: initials, size: 34),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  email,
                  style: theme.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle case final String subtitle)
                  Text(
                    subtitle,
                    style: theme.tiny,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          if (active)
            Icon(LucideIcons.check, size: 17, color: scheme.primary)
          else
            Icon(
              LucideIcons.chevronRight,
              size: 17,
              color: scheme.mutedForeground,
            ),
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(
        selected: active,
        label: active ? '$email, signed in' : email,
        excludeSemantics: true,
        child: row,
      );
    }

    return AppPressable(
      onTap: onTap!,
      label: 'Switch to $email',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: row,
        );
      },
    );
  }
}

/// "Add another account", and anything else that is an action rather than an
/// identity.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap ?? () {},
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          decoration: ShapeDecoration(
            color: state.hovered ? scheme.accent : null,
            shape: AppTheme.squircle(
              color: state.focused ? scheme.ring : AppTheme.hidden(scheme.ring),
              width: 2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: Space.sm,
            ),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(icon, size: 17, color: scheme.mutedForeground),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    label,
                    style: theme.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
