import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import '../update/update_dialog.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/dialog_close_button.dart';
import '../widgets/ui/initials_avatar.dart';
import 'auth_providers.dart';
import 'auth_repository.dart';
import 'session.dart';

/// Who you are, which shop you are in, and the two things you can do here:
/// hand out an invite code, or sign out.
Future<void> showAccountDialog(BuildContext context) => showShadDialog<void>(
  context: context,
  builder: (BuildContext context) => const _AccountDialog(),
);

class _AccountDialog extends ConsumerStatefulWidget {
  const _AccountDialog();

  @override
  ConsumerState<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends ConsumerState<_AccountDialog> {
  String? _code;
  String? _error;
  bool _busy = false;
  bool _copied = false;

  Future<void> _createInvite() async {
    final Membership? member = ref.read(membershipProvider).value;
    if (member == null || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final String code = await ref
          .read(authRepositoryProvider)
          .createInvite(orgId: member.orgId);
      if (mounted) setState(() => _code = code);
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code!));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _signOut() async {
    Navigator.of(context).pop();
    await ref.read(authRepositoryProvider).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Membership? member = ref.watch(membershipProvider).value;
    if (member == null) return const SizedBox.shrink();

    return ShadDialog(
      title: Semantics(header: true, child: const Text('Your account')),
      description: Text(member.orgName),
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
          onPressed: _signOut,
          child: const ButtonLabel('Sign out'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              InitialsAvatar(initials: member.initials, size: 38),
              const SizedBox(width: Space.md),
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
            ],
          ),
          if (member.canInvite) ...<Widget>[
            const SizedBox(height: Space.lg),
            const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            const SizedBox(height: Space.lg),
            Semantics(
              header: true,
              child: Text('Invite a teammate', style: theme.cardTitle),
            ),
            const SizedBox(height: Space.xs),
            Text(
              'They create a login, then redeem this code. It works once and '
              'expires in 14 days.',
              style: theme.tiny,
            ),
            const SizedBox(height: Space.md),
            if (_code == null)
              ShadButton.outline(
                height: 48,
                onPressed: _busy ? null : _createInvite,
                child: const ButtonLabel('Create invite code'),
              )
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      label: 'Invite code $_code',
                      excludeSemantics: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md,
                          vertical: Space.sm + 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.muted,
                          borderRadius: theme.radius,
                        ),
                        child: Text(
                          _code!,
                          style: theme.bodyStrong.copyWith(letterSpacing: 2),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  ShadButton.outline(
                    size: ShadButtonSize.sm,
                    height: 48,
                    onPressed: _copy,
                    child: ButtonLabel(_copied ? 'Copied' : 'Copy'),
                  ),
                ],
              ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: Space.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: theme.tiny.copyWith(color: theme.dangerText),
                ),
              ),
            ],
          ],
          const UpdateSection(),
        ],
      ),
    );
  }
}
