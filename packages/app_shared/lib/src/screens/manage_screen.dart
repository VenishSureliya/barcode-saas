import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_surface.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/approval_row.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/initials_avatar.dart';
import '../widgets/ui/loading_trace.dart';
import '../widgets/ui/page_action.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/role_chip.dart';
import '../widgets/ui/stat_tile.dart';
import '../widgets/ui/wrapping_button.dart';
import 'outlets_section.dart';

/// Manage: people, outlets, keys and the two approval queues.
///
/// The old Team and Outlets pages were two halves of the same job - running
/// the business between sales - so they now share one owner-only destination.
/// Every owner is equal here: there is no primary owner to appeal to, and no
/// owner can remove another.
class ManageScreen extends ConsumerStatefulWidget {
  const ManageScreen({required this.role, super.key});

  final BusinessRole role;

  @override
  ConsumerState<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends ConsumerState<ManageScreen> {
  BusinessKey? _newKey;
  bool _leaveRequested = false;
  BusinessRole? _creatingRole;
  bool _businessActionBusy = false;
  final Set<String> _pendingJoins = <String>{};
  final Set<String> _pendingChanges = <String>{};
  final Set<String> _pendingKeys = <String>{};
  final Set<String> _pendingMembers = <String>{};

  Future<void> _createKey(BusinessRole role) async {
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null || _creatingRole != null) return;
    setState(() => _creatingRole = role);
    try {
      final BusinessKey key = await ref
          .read(tenancyRepositoryProvider)
          .createKey(businessId, role);
      if (!mounted) return;
      refreshBusiness(ref);
      setState(() => _newKey = key);
    } on Object catch (error) {
      _toast(
        'The key was not created',
        failureMessage(error),
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _creatingRole = null);
    }
  }

  Future<void> _revoke(BusinessKey key) async {
    if (_pendingKeys.contains(key.id)) return;
    setState(() => _pendingKeys.add(key.id));
    try {
      await ref.read(tenancyRepositoryProvider).revokeKey(key.id);
      if (!mounted) return;
      refreshBusiness(ref);
      if (_newKey?.id == key.id) {
        setState(() => _newKey = null);
      }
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
    } finally {
      if (mounted) setState(() => _pendingKeys.remove(key.id));
    }
  }

  Future<void> _decideJoin(JoinRequest request, bool approve) async {
    if (_pendingJoins.contains(request.id)) return;
    setState(() => _pendingJoins.add(request.id));
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideJoin(request.id, approve: approve);
      if (!mounted) return;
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
    } finally {
      if (mounted) setState(() => _pendingJoins.remove(request.id));
    }
  }

  Future<void> _decideChange(ChangeRequest request, bool approve) async {
    if (_pendingChanges.contains(request.id)) return;
    setState(() => _pendingChanges.add(request.id));
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideChange(request.id, approve: approve);
      if (!mounted) return;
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
    } finally {
      if (mounted) setState(() => _pendingChanges.remove(request.id));
    }
  }

  Future<void> _setActive(Member member, bool active) async {
    if (_pendingMembers.contains(member.membershipId)) return;
    setState(() => _pendingMembers.add(member.membershipId));
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .setMemberActive(member.membershipId, active);
      if (!mounted) return;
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
    } finally {
      if (mounted) setState(() => _pendingMembers.remove(member.membershipId));
    }
  }

  Future<void> _requestLeave(int owners) async {
    if (_businessActionBusy) return;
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
      if (confirmed != true || !mounted) return;
      setState(() => _businessActionBusy = true);

      try {
        await ref.read(tenancyRepositoryProvider).deleteBusiness(businessId);
        if (!mounted) return;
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
      } finally {
        if (mounted) setState(() => _businessActionBusy = false);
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
    if (confirmed != true || !mounted) return;
    setState(() => _businessActionBusy = true);

    try {
      await ref.read(tenancyRepositoryProvider).requestLeave(businessId);
      if (!mounted) return;
      setState(() => _leaveRequested = true);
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
    } finally {
      if (mounted) setState(() => _businessActionBusy = false);
    }
  }

  Future<bool?> _confirm({
    required String title,
    required String body,
    required String confirm,
  }) {
    return showAppDialog<bool>(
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
    final bool teamReady = team.hasValue;
    final bool keysReady = keys.hasValue;
    final bool requestsReady = joins.hasValue && changes.hasValue;
    final List<Member> people = teamReady
        ? team.value ?? const <Member>[]
        : const <Member>[];
    final int owners = people
        .where(
          (Member member) => member.role == BusinessRole.owner && member.active,
        )
        .length;
    // The strip answers before any list does: who is here, who can decide, and
    // whether anything is waiting on an owner. Until each read has answered,
    // the figure is a dash rather than a made-up zero.
    final int active = people.where((Member member) => member.active).length;
    final int waiting = requestsReady
        ? (joins.value ?? const <JoinRequest>[]).length +
              (changes.value ?? const <ChangeRequest>[]).length
        : 0;
    final List<BusinessKey> openKeys = keysReady
        ? (keys.value ?? const <BusinessKey>[])
              .where((BusinessKey key) => key.isOpen)
              .toList()
        : const <BusinessKey>[];
    final String teamPendingMemo = team.hasError
        ? 'could not read the team'
        : 'reading the team…';
    final String requestsPendingMemo = joins.hasError || changes.hasError
        ? 'could not read requests'
        : 'reading requests…';
    final String keysPendingMemo = keys.hasError
        ? 'could not read keys'
        : 'reading keys…';

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(teamProvider.future),
        () => ref.read(joinRequestsProvider.future),
        () => ref.read(changeRequestsProvider.future),
        () => ref.read(businessKeysProvider.future),
        () => ref.read(outletsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(outletComparisonProvider.future),
      ]),
      actions: <Widget>[
        if (widget.role == BusinessRole.owner)
          PageAction(
            label: 'Add outlet',
            icon: LucideIcons.plus,
            primary: true,
            onPressed: () => openOutletForm(context),
          ),
      ],
      children: <Widget>[
        if (widget.role == BusinessRole.owner) ...<Widget>[
          _MoneyHelperRow(theme: theme),
          const SizedBox(height: Space.lg),
        ],
        StatStrip(
          tiles: <Widget>[
            StatTile(
              label: 'People',
              value: teamReady ? '${people.length}' : '—',
              memo: !teamReady
                  ? teamPendingMemo
                  : people.isEmpty
                  ? 'nobody yet'
                  : active == 1
                  ? '1 can work today'
                  : '$active can work today',
              lead: true,
            ),
            StatTile(
              label: 'Owners',
              value: teamReady ? '$owners' : '—',
              memo: !teamReady
                  ? teamPendingMemo
                  : owners == 1
                  ? 'you are the only owner'
                  : 'an owner cannot be suspended',
            ),
            StatTile(
              label: 'Waiting',
              value: requestsReady ? '$waiting' : '—',
              memo: !requestsReady
                  ? requestsPendingMemo
                  : waiting == 0
                  ? 'nothing to decide'
                  : waiting == 1
                  ? 'one decision to make'
                  : '$waiting decisions to make',
            ),
            StatTile(
              label: 'Open keys',
              value: keysReady ? '${openKeys.length}' : '—',
              memo: !keysReady
                  ? keysPendingMemo
                  : openKeys.isEmpty
                  ? 'none unredeemed'
                  : 'unredeemed',
            ),
          ],
        ),
        const SizedBox(height: Space.xxl),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < pending.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _JoinRow(
                          request: pending[i],
                          busy: _pendingJoins.contains(pending[i].id),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < pending.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _ChangeRow(
                          request: pending[i],
                          busy: _pendingChanges.contains(pending[i].id),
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
              return AppTable(
                minWidth: 520,
                stackBelow: 520,
                columns: const <AppColumn>[
                  AppColumn('Person', flex: 3),
                  AppColumn('Role', flex: 1),
                  AppColumn('Joined', flex: 1),
                  AppColumn('Access', width: 88, numeric: true),
                ],
                rows: <List<Widget>>[
                  for (final Member member in all)
                    <Widget>[
                      Row(
                        children: <Widget>[
                          InitialsAvatar(initials: member.initials, size: 26),
                          const SizedBox(width: Space.sm),
                          Flexible(
                            child: Text(
                              member.fullName,
                              style: theme.bodyStrong,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      Text(member.role.label, style: theme.body),
                      Text(
                        DateFormat('d MMM yyyy').format(member.joinedAt),
                        style: theme.body,
                      ),
                      if (member.role == BusinessRole.owner)
                        Text('Owner', style: theme.tiny)
                      else
                        MergeSemantics(
                          child: Semantics(
                            label: _pendingMembers.contains(member.membershipId)
                                ? 'Saving access for ${member.fullName}'
                                : 'Can work, ${member.fullName}',
                            child: ShadSwitch(
                              value: member.active,
                              enabled: !_pendingMembers.contains(
                                member.membershipId,
                              ),
                              duration: Motion.of(context, Motion.fast),
                              onChanged:
                                  _pendingMembers.contains(member.membershipId)
                                  ? null
                                  : (bool active) => _setActive(member, active),
                            ),
                          ),
                        ),
                    ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: Space.xxl),
        OutletsSection(role: widget.role),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Keys',
          subtitle:
              'A key is spent when it is redeemed. The person still waits for '
              'your approval.',
          stackTrailing: true,
          trailing: Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: <Widget>[
              ShadButton.outline(
                height: 48,
                enabled: _creatingRole == null,
                leading: _creatingRole == BusinessRole.employee
                    ? const BusyDots(size: 3)
                    : null,
                onPressed: _creatingRole == null
                    ? () => _createKey(BusinessRole.employee)
                    : null,
                child: ButtonLabel(
                  _creatingRole == BusinessRole.employee
                      ? 'Creating key…'
                      : 'Create employee key',
                ),
              ),
              ShadButton.outline(
                height: 48,
                enabled: _creatingRole == null,
                leading: _creatingRole == BusinessRole.owner
                    ? const BusyDots(size: 3)
                    : null,
                onPressed: _creatingRole == null
                    ? () => _createKey(BusinessRole.owner)
                    : null,
                child: ButtonLabel(
                  _creatingRole == BusinessRole.owner
                      ? 'Creating key…'
                      : 'Create co-owner key',
                ),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (_newKey case final BusinessKey key) ...<Widget>[
                _NewKey(
                  businessKey: key,
                  onRevoke: () => _revoke(key),
                  revokeBusy: _pendingKeys.contains(key.id),
                ),
                const SizedBox(height: Space.md),
              ],
              AsyncContent<List<BusinessKey>>(
                value: keys,
                loading: 'Reading keys',
                onRetry: () => ref.invalidate(businessKeysProvider),
                builder: (List<BusinessKey> all) {
                  // The freshly minted key is shown in the card above with its
                  // own copy and revoke controls, so the table lists the rest.
                  final List<BusinessKey> open = all
                      .where(
                        (BusinessKey key) =>
                            key.isOpen && key.id != _newKey?.id,
                      )
                      .toList();
                  if (open.isEmpty) {
                    if (_newKey != null) return const SizedBox.shrink();
                    return Text('No unused keys.', style: theme.muted);
                  }
                  return AppTable(
                    minWidth: 560,
                    stackBelow: 520,
                    columns: const <AppColumn>[
                      AppColumn('Code', flex: 2),
                      AppColumn('Role', flex: 1),
                      AppColumn('Expires', flex: 1),
                      AppColumn('', width: 124),
                    ],
                    rows: <List<Widget>>[
                      for (final BusinessKey key in open)
                        <Widget>[
                          Text(
                            key.code,
                            style: theme.figure.copyWith(letterSpacing: 1.5),
                          ),
                          Text(keyRoleLabel(key.role), style: theme.body),
                          Text(
                            DateFormat('d MMM').format(key.expiresAt),
                            style: theme.body,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: _RevokeKeyButton(
                              code: key.code,
                              busy: _pendingKeys.contains(key.id),
                              onPressed: () => _revoke(key),
                            ),
                          ),
                        ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.xxl),
        if (teamReady)
          _BusinessFooter(
            owners: owners,
            leaveRequested: _leaveRequested,
            busy: _businessActionBusy,
            onLeave: () => _requestLeave(owners),
          ),
      ],
    );
  }
}

/// A compact pointer from Manage to the shop's customer and supplier lists.
/// People often look for them under Manage, so the page names where they live
/// and gives one labelled tap into each Money tab.
class _MoneyHelperRow extends StatelessWidget {
  const _MoneyHelperRow({required this.theme});

  final ShadThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text('Customers & suppliers are in Money:', style: theme.tiny),
        WrappingButton(
          label: 'Customers & udhaar',
          variant: AppButtonVariant.outline,
          leading: const Icon(LucideIcons.handCoins, size: 16),
          onPressed: () => context.go(AppPath.financeTab('udhaar')),
        ),
        WrappingButton(
          label: 'Suppliers & bills',
          variant: AppButtonVariant.outline,
          leading: const Icon(LucideIcons.receiptText, size: 16),
          onPressed: () => context.go(AppPath.financeTab('payables')),
        ),
      ],
    );
  }
}

/// The one thing a page like this has to end with, said plainly.
///
/// It is a line on the paper rather than another card: the boxes above are the
/// team, and this is a decision about the whole business, so it reads as the
/// page's closing paragraph instead of five stacked panels pretending to be a
/// dashboard.
class _BusinessFooter extends StatelessWidget {
  const _BusinessFooter({
    required this.owners,
    required this.leaveRequested,
    required this.onLeave,
    this.busy = false,
  });

  final int owners;
  final bool leaveRequested;
  final bool busy;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool alone = owners <= 1;

    return Container(
      padding: const EdgeInsets.only(top: Space.lg),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            alone ? 'This business' : 'Leaving this business',
            style: theme.cardTitle,
          ),
          const SizedBox(height: Space.xs),
          Text(
            alone
                ? 'You are the only owner, so this is a deletion rather than a '
                      'departure. Sales and stock history stay for the record.'
                : 'With $owners owners, leaving is a request to the developer.',
            style: theme.tiny,
          ),
          const SizedBox(height: Space.md),
          if (alone)
            ShadButton.destructive(
              height: 48,
              enabled: !busy,
              leading: const Icon(LucideIcons.trash2, size: 15),
              onPressed: busy ? null : onLeave,
              child: ButtonLabel(busy ? 'Deleting…' : 'Delete business'),
            )
          else
            ShadButton.outline(
              height: 48,
              enabled: !leaveRequested && !busy,
              leading: const Icon(LucideIcons.logOut, size: 15),
              onPressed: leaveRequested || busy ? null : onLeave,
              child: ButtonLabel(
                busy
                    ? 'Sending request…'
                    : leaveRequested
                    ? 'Request sent'
                    : 'Request to leave',
              ),
            ),
        ],
      ),
    );
  }
}

class _JoinRow extends StatelessWidget {
  const _JoinRow({
    required this.request,
    required this.onDecide,
    this.busy = false,
  });

  final JoinRequest request;
  final ValueChanged<bool> onDecide;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: ApprovalRow(
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            NameWithRole(
              name: request.memberName,
              role: request.role,
              style: theme.bodyStrong,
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
          ],
        ),
        actions: ApprovalActions(
          subject: request.memberName,
          busy: busy,
          onApprove: () => onDecide(true),
          onDecline: () => onDecide(false),
        ),
      ),
    );
  }
}

class _ChangeRow extends ConsumerWidget {
  const _ChangeRow({
    required this.request,
    required this.onDecide,
    this.busy = false,
  });

  final ChangeRequest request;
  final ValueChanged<bool> onDecide;
  final bool busy;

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

    final String heading = '${request.kind.label} $name';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: ApprovalRow(
        details: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              heading,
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
              Text(
                'New price ${formatPaise(price.toInt())}',
                style: theme.tiny,
              ),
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
          ],
        ),
        actions: ApprovalActions(
          subject: heading,
          busy: busy,
          onApprove: () => onDecide(true),
          onDecline: () => onDecide(false),
        ),
      ),
    );
  }
}

class _RevokeKeyButton extends StatelessWidget {
  const _RevokeKeyButton({
    required this.code,
    required this.onPressed,
    this.busy = false,
  });

  final String code;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Semantics(
      button: true,
      enabled: !busy,
      label: 'Revoke key $code',
      onTap: busy ? null : onPressed,
      excludeSemantics: true,
      child: ShadButton.outline(
        height: AppTheme.controlHeight,
        enabled: !busy,
        foregroundColor: theme.dangerText,
        hoverForegroundColor: theme.dangerText,
        leading: busy
            ? BusyDots(size: 3, color: theme.dangerText)
            : Icon(LucideIcons.ban, size: 15, color: theme.dangerText),
        onPressed: busy ? null : onPressed,
        child: ButtonLabel(busy ? 'Revoking…' : 'Revoke'),
      ),
    );
  }
}

class _NewKey extends StatelessWidget {
  const _NewKey({
    required this.businessKey,
    required this.onRevoke,
    this.revokeBusy = false,
  });

  final BusinessKey businessKey;
  final VoidCallback onRevoke;
  final bool revokeBusy;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String code = businessKey.code;
    final String roleLabel = keyRoleLabel(businessKey.role);

    final Widget codeText = Text(
      code,
      style: theme.figure.copyWith(fontSize: 16, letterSpacing: 2),
    );
    final Widget roleChip = RoleChip(label: roleLabel);
    final Widget copyButton = ShadButton.outline(
      height: AppTheme.controlHeight,
      onPressed: () async {
        try {
          await Clipboard.setData(ClipboardData(text: code));
          if (!context.mounted) return;
          showAppToast(
            context,
            title: 'Key copied',
            description: 'Paste it into a message for the person joining.',
            tone: AppToastTone.success,
          );
        } on Object catch (error) {
          if (!context.mounted) return;
          showAppToast(
            context,
            title: 'The key was not copied',
            description: failureMessage(error),
            tone: AppToastTone.error,
          );
        }
      },
      child: const ButtonLabel('Copy'),
    );
    final Widget revokeButton = _RevokeKeyButton(
      code: code,
      busy: revokeBusy,
      onPressed: onRevoke,
    );

    return AppSurface(
      padding: const EdgeInsets.all(Space.md),
      color: theme.quiet,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (constraints.maxWidth >= 520) {
            return Row(
              children: <Widget>[
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    label: 'New $roleLabel key $code',
                    child: ExcludeSemantics(
                      child: Row(
                        children: <Widget>[
                          Flexible(child: codeText),
                          const SizedBox(width: Space.sm),
                          roleChip,
                        ],
                      ),
                    ),
                  ),
                ),
                copyButton,
                const SizedBox(width: Space.sm),
                revokeButton,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                liveRegion: true,
                label: 'New $roleLabel key $code',
                child: ExcludeSemantics(child: codeText),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: <Widget>[
                  ExcludeSemantics(child: roleChip),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: <Widget>[copyButton, revokeButton],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
