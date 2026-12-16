import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_surface.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/initials_avatar.dart';
import '../widgets/ui/page_scaffold.dart';

/// People, keys and the two approval queues.
///
/// Only an owner sees this screen. Every owner is equal here: there is no
/// primary owner to appeal to, and no owner can remove another.
class TeamScreen extends ConsumerStatefulWidget {
  const TeamScreen({super.key});

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> {
  String? _newKey;
  bool _leaveRequested = false;

  Future<void> _createKey(BusinessRole role) async {
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;
    try {
      final String code = await ref
          .read(tenancyRepositoryProvider)
          .createKey(businessId, role);
      refreshBusiness(ref);
      if (mounted) setState(() => _newKey = code);
    } on Object catch (error) {
      _toast(
        'The key was not created',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _revoke(String keyId) async {
    try {
      await ref.read(tenancyRepositoryProvider).revokeKey(keyId);
      refreshBusiness(ref);
      _toast(
        'Key revoked',
        'Nobody can redeem it now.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      _toast(
        'The key was not revoked',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _decideJoin(JoinRequest request, bool approve) async {
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideJoin(request.id, approve: approve);
      refreshBusiness(ref);
      // A decision can change the team, which the session lists.
      ref.invalidate(sessionProvider);
      _toast(
        approve ? 'Approved' : 'Declined',
        approve
            ? '${request.memberName} can now work in this business.'
            : '${request.memberName} was not added.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      _toast(
        'The decision was not saved',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _decideChange(ChangeRequest request, bool approve) async {
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideChange(request.id, approve: approve);
      refreshBusiness(ref);
      _toast(
        approve ? 'Change applied' : 'Change declined',
        approve
            ? 'The catalogue is updated for every outlet.'
            : 'The catalogue was left as it was.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      _toast(
        'The decision was not saved',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _setActive(Member member, bool active) async {
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .setMemberActive(member.membershipId, active);
      refreshBusiness(ref);
      _toast(
        active ? 'Access restored' : 'Access suspended',
        active
            ? '${member.fullName} can work again.'
            : '${member.fullName} can no longer sell or see stock.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      _toast(
        'That did not work',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _requestLeave(int owners) async {
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    if (canDeleteBusiness(owners)) {
      final bool? confirmed = await _confirm(
        title: 'Delete this business?',
        body:
            'You are the only owner, so this is a deletion, not a departure. '
            'Memberships are revoked, the business is archived, and its sales '
            'and stock history stay for the record. This cannot be undone from '
            'the app.',
        confirm: 'Delete business',
      );
      if (confirmed != true) return;

      try {
        await ref.read(tenancyRepositoryProvider).deleteBusiness(businessId);
        ref.invalidate(sessionProvider);
        _toast(
          'Business deleted',
          'It is archived; its history is kept.',
          tone: AppToastTone.success,
        );
      } on Object catch (error) {
        _toast(
          'The business was not deleted',
          failureMessage(error),
          tone: AppToastTone.error,
        );
      }
      return;
    }

    final bool? confirmed = await _confirm(
      title: 'Ask the developer to leave?',
      body:
          'With more than one owner nobody can leave on their own. The '
          'developer decides, and the other owners keep the business running '
          'while you wait.',
      confirm: 'Send request',
    );
    if (confirmed != true) return;

    try {
      await ref.read(tenancyRepositoryProvider).requestLeave(businessId);
      if (mounted) setState(() => _leaveRequested = true);
      _toast(
        'Request sent',
        'The developer will decide.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      _toast(
        'The request was not sent',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String body,
    required String confirm,
  }) {
    return showShadDialog<bool>(
      context: context,
      builder: (BuildContext context) => AppDialog(
        title: Semantics(header: true, child: Text(title)),
        description: Text(body),
        maxWidth: 420,
        actions: <Widget>[
          ShadButton.outline(
            height: 48,
            onPressed: () => Navigator.of(context).pop(false),
            child: const ButtonLabel('Cancel'),
          ),
          ShadButton.destructive(
            height: 48,
            onPressed: () => Navigator.of(context).pop(true),
            child: ButtonLabel(confirm),
          ),
        ],
      ),
    );
  }

  void _toast(
    String title,
    String message, {
    AppToastTone tone = AppToastTone.info,
  }) {
    if (!mounted) return;
    showAppToast(context, title: title, description: message, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Member>> team = ref.watch(teamProvider);
    final AsyncValue<List<JoinRequest>> joins = ref.watch(joinRequestsProvider);
    final AsyncValue<List<ChangeRequest>> changes = ref.watch(
      changeRequestsProvider,
    );
    final AsyncValue<List<BusinessKey>> keys = ref.watch(businessKeysProvider);
    final ShadThemeData theme = ShadTheme.of(context);
    final int owners = (team.value ?? const <Member>[])
        .where(
          (Member member) => member.role == BusinessRole.owner && member.active,
        )
        .length;

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(teamProvider.future),
        () => ref.read(joinRequestsProvider.future),
        () => ref.read(changeRequestsProvider.future),
        () => ref.read(businessKeysProvider.future),
      ]),
      children: <Widget>[
        AsyncContent<List<JoinRequest>>(
          value: joins,
          height: 80,
          loading: 'Reading join requests',
          onRetry: () => ref.invalidate(joinRequestsProvider),
          builder: (List<JoinRequest> pending) {
            if (pending.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppPanel(
                  title: 'Waiting to join',
                  eyebrow: pending.length == 1
                      ? '1 request'
                      : '${pending.length} requests',
                  trailing: const ShadBadge.destructive(child: Text('Decide')),
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < pending.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _JoinRow(
                          request: pending[i],
                          onDecide: (bool approve) =>
                              _decideJoin(pending[i], approve),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
              ],
            );
          },
        ),
        AsyncContent<List<ChangeRequest>>(
          value: changes,
          height: 80,
          loading: 'Reading catalogue proposals',
          onRetry: () => ref.invalidate(changeRequestsProvider),
          builder: (List<ChangeRequest> pending) {
            if (pending.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppPanel(
                  title: 'Catalogue changes',
                  eyebrow: pending.length == 1
                      ? '1 proposal'
                      : '${pending.length} proposals',
                  subtitle:
                      'An employee proposed these. Approving applies them to '
                      'every outlet at once.',
                  child: Column(
                    children: <Widget>[
                      for (int i = 0; i < pending.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _ChangeRow(
                          request: pending[i],
                          onDecide: (bool approve) =>
                              _decideChange(pending[i], approve),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
              ],
            );
          },
        ),
        AppPanel(
          title: 'Keys',
          subtitle:
              'A key is spent when it is redeemed. The person still waits for '
              'your approval.',
          stackTrailing: true,
          trailing: Wrap(
            spacing: Space.sm,
            children: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: () => _createKey(BusinessRole.employee),
                child: const ButtonLabel('Employee'),
              ),
              ShadButton(
                height: 48,
                onPressed: () => _createKey(BusinessRole.owner),
                child: const ButtonLabel('Co-owner'),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_newKey case final String code) ...<Widget>[
                _NewKey(code: code),
                const SizedBox(height: Space.md),
              ],
              AsyncContent<List<BusinessKey>>(
                value: keys,
                loading: 'Reading keys',
                onRetry: () => ref.invalidate(businessKeysProvider),
                builder: (List<BusinessKey> open) {
                  if (open.isEmpty) {
                    return Text(
                      'No unused keys.',
                      style: ShadTheme.of(context).muted,
                    );
                  }
                  return Column(
                    children: <Widget>[
                      for (int i = 0; i < open.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _KeyRow(
                          businessKey: open[i],
                          onRevoke: () => _revoke(open[i].id),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'People',
          subtitle: 'Owners cannot be suspended here, including you.',
          child: AsyncContent<List<Member>>(
            value: team,
            height: 180,
            loading: 'Reading your team',
            onRetry: () => ref.invalidate(teamProvider),
            builder: (List<Member> all) {
              if (all.isEmpty) {
                return const EmptyState(
                  title: 'Nobody yet',
                  body: 'You are the first owner.',
                  icon: LucideIcons.users,
                );
              }
              return Column(
                children: <Widget>[
                  for (int i = 0; i < all.length; i++) ...<Widget>[
                    if (i > 0)
                      Container(height: 1, color: theme.colorScheme.border),
                    _MemberRow(
                      member: all[i],
                      onActiveChanged: (bool active) =>
                          _setActive(all[i], active),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: owners > 1 ? 'Leaving this business' : 'This business',
          subtitle: owners > 1
              ? 'With $owners owners, leaving is a request to the developer.'
              : 'You are the only owner, so you can delete the business.',
          child: Align(
            alignment: Alignment.centerLeft,
            child: owners > 1
                ? ShadButton.outline(
                    height: 48,
                    leading: const Icon(LucideIcons.logOut, size: 15),
                    onPressed: _leaveRequested
                        ? null
                        : () => _requestLeave(owners),
                    child: ButtonLabel(
                      _leaveRequested ? 'Request sent' : 'Request to leave',
                    ),
                  )
                : ShadButton.destructive(
                    height: 48,
                    leading: const Icon(LucideIcons.trash2, size: 15),
                    onPressed: () => _requestLeave(owners),
                    child: const ButtonLabel('Delete business'),
                  ),
          ),
        ),
      ],
    );
  }
}

class _JoinRow extends StatelessWidget {
  const _JoinRow({required this.request, required this.onDecide});

  final JoinRequest request;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  request.memberName,
                  style: theme.bodyStrong,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ShadBadge.secondary(child: Text(request.role.label)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Redeemed a key on '
            '${DateFormat('d MMM, HH:mm').format(request.requestedAt)}',
            style: theme.tiny,
          ),
          if (request.note case final String note) ...<Widget>[
            const SizedBox(height: 2),
            Text(note, style: theme.tiny),
          ],
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            children: <Widget>[
              ShadButton(
                height: 48,
                onPressed: () => onDecide(true),
                child: const ButtonLabel('Approve'),
              ),
              ShadButton.outline(
                height: 48,
                onPressed: () => onDecide(false),
                child: const ButtonLabel('Decline'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChangeRow extends ConsumerWidget {
  const _ChangeRow({required this.request, required this.onDecide});

  final ChangeRequest request;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String name = '${request.payload['name'] ?? 'a product'}';
    final Object? price = request.payload['price_paise'];
    final Object? openingQty = request.payload['opening_qty'];
    final Object? openingOutlet = request.payload['opening_outlet'];
    final Object? unit = request.payload['unit'];
    String? outletName;
    for (final Outlet outlet
        in ref.watch(outletsProvider).value ?? const <Outlet>[]) {
      if (outlet.id == openingOutlet) {
        outletName = outlet.name;
        break;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '${request.kind.label} $name',
            style: theme.bodyStrong,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            'Proposed by ${request.requesterName ?? 'an employee'} · '
            '${DateFormat('d MMM, HH:mm').format(request.requestedAt)}',
            style: theme.tiny,
          ),
          if (price is num) ...<Widget>[
            const SizedBox(height: 2),
            Text('New price ${formatPaise(price.toInt())}', style: theme.tiny),
          ],
          if (openingQty is num && openingQty > 0) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              'Opening stock ${formatQty(openingQty.toDouble())} '
              '${unit is String && unit.isNotEmpty ? unit : 'units'}'
              '${outletName == null ? '' : ' at $outletName'}',
              style: theme.tiny,
            ),
          ],
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            children: <Widget>[
              ShadButton(
                height: 48,
                onPressed: () => onDecide(true),
                child: const ButtonLabel('Approve'),
              ),
              ShadButton.outline(
                height: 48,
                onPressed: () => onDecide(false),
                child: const ButtonLabel('Decline'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NewKey extends StatelessWidget {
  const _NewKey({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      liveRegion: true,
      label: 'New key $code',
      child: ExcludeSemantics(
        child: AppSurface(
          padding: const EdgeInsets.all(Space.md),
          color: theme.quiet,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  code,
                  style: theme.figure.copyWith(fontSize: 16, letterSpacing: 2),
                ),
              ),
              Semantics(
                label: 'Copy key',
                child: ShadButton.outline(
                  height: 48,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                  },
                  child: const ButtonLabel('Copy'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.businessKey, required this.onRevoke});

  final BusinessKey businessKey;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  businessKey.code,
                  style: theme.figure.copyWith(letterSpacing: 1.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${businessKey.role.label} · expires '
                  '${DateFormat('d MMM').format(businessKey.expiresAt)}',
                  style: theme.tiny,
                ),
              ],
            ),
          ),
          Semantics(
            label: 'Revoke key ${businessKey.code}',
            child: ShadIconButton.ghost(
              width: 48,
              height: 48,
              icon: Icon(
                LucideIcons.ban,
                size: 16,
                color: theme.colorScheme.mutedForeground,
              ),
              onPressed: onRevoke,
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.onActiveChanged});

  final Member member;
  final ValueChanged<bool> onActiveChanged;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = member.role == BusinessRole.owner;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Row(
        children: <Widget>[
          InitialsAvatar(initials: member.initials),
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
                Text(
                  '${member.role.label} · joined '
                  '${DateFormat('d MMM yyyy').format(member.joinedAt)}',
                  style: theme.tiny,
                ),
              ],
            ),
          ),
          if (!owner)
            MergeSemantics(
              child: Semantics(
                label: 'Can work, ${member.fullName}',
                child: ShadSwitch(
                  value: member.active,
                  onChanged: onActiveChanged,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
