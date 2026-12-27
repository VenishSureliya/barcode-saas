import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/account_screen.dart';
import '../auth/auth_providers.dart';
import '../auth/auth_repository.dart';
import '../auth/session.dart';
import '../feedback.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_text_field.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/loading_trace.dart';
import '../widgets/ui/reveal.dart';

/// Shown between signing in and belonging to a business.
///
/// Two doors: open a business (you own it) or redeem a key from someone who
/// already runs one. Redemption produces a request, not a membership, so a
/// third state follows - waiting for an owner - and the same screen shows it.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({required this.session, super.key});

  final Session session;

  Future<void> _checkAgain(WidgetRef ref) async {
    ref.invalidate(myJoinRequestsProvider);
    ref.invalidate(sessionProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<JoinRequest> requests =
        ref.watch(myJoinRequestsProvider).value ?? const <JoinRequest>[];

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: RevealGroup(
                child: Reveal(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(width: 220, child: BrandMark()),
                      const SizedBox(height: Space.huge),
                      Text('No business yet', style: theme.eyebrow),
                      const SizedBox(height: Space.md),
                      Semantics(
                        header: true,
                        child: Text(
                          'One more step',
                          style: theme.pageTitle.copyWith(
                            fontSize: 44,
                            letterSpacing: -1.6,
                            height: 1.04,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Text(
                          'Signed in as '
                          '${session.account.email ?? 'this account'}, but not '
                          'part of a business yet. Open one, or join with a key '
                          'from its owner.',
                          style: theme.lead.copyWith(
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      SizedBox(
                        height: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: theme.colorScheme.border,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (requests.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.xl),
                        _RequestsPanel(
                          requests: requests,
                          onCheckAgain: () => _checkAgain(ref),
                        ),
                      ],
                      const SizedBox(height: Space.xl),
                      LayoutBuilder(
                        builder:
                            (BuildContext context, BoxConstraints constraints) {
                              final bool wide = constraints.maxWidth >= 620;
                              final Widget create = _CreateBusinessCard(
                                session: session,
                              );
                              final Widget join = _JoinCard(session: session);
                              if (!wide) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    create,
                                    const SizedBox(height: Space.md),
                                    join,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(child: create),
                                  const SizedBox(width: Space.md),
                                  Expanded(child: join),
                                ],
                              );
                            },
                      ),
                      const SizedBox(height: Space.md),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Text('Not your account?', style: theme.muted),
                          ShadButton.link(
                            onPressed: () => openAccountPage(context),
                            foregroundColor: theme.link,
                            height: 48,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.sm,
                              vertical: Space.sm,
                            ),
                            child: const ButtonLabel('Switch account'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RequestsPanel extends StatelessWidget {
  const _RequestsPanel({required this.requests, required this.onCheckAgain});

  final List<JoinRequest> requests;
  final VoidCallback onCheckAgain;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Waiting for an owner',
      eyebrow: 'Your requests',
      trailing: ShadButton.outline(
        height: 48,
        onPressed: onCheckAgain,
        child: const ButtonLabel('Check again'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final JoinRequest request in requests) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    request.businessName.isEmpty
                        ? 'A business'
                        : request.businessName,
                    style: theme.bodyStrong,
                  ),
                ),
                Text(request.role.label, style: theme.tiny),
                const SizedBox(width: Space.sm),
                _StatusBadge(status: request.status),
              ],
            ),
            const SizedBox(height: Space.xs),
          ],
          Text(
            'A key is spent when it is redeemed. An owner of that business '
            'still has to approve you before you can sell.',
            style: theme.tiny,
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final RequestStatus status;

  @override
  Widget build(BuildContext context) {
    final String label = switch (status) {
      RequestStatus.pending => 'Pending',
      RequestStatus.approved => 'Approved',
      RequestStatus.rejected => 'Declined',
      RequestStatus.cancelled => 'Cancelled',
    };
    return status == RequestStatus.rejected
        ? ShadBadge.destructive(child: Text(label))
        : ShadBadge.secondary(child: Text(label));
  }
}

class _CreateBusinessCard extends ConsumerStatefulWidget {
  const _CreateBusinessCard({required this.session});

  final Session session;

  @override
  ConsumerState<_CreateBusinessCard> createState() =>
      _CreateBusinessCardState();
}

class _CreateBusinessCardState extends ConsumerState<_CreateBusinessCard> {
  final TextEditingController _business = TextEditingController();
  final TextEditingController _outlet = TextEditingController();
  late final TextEditingController _name = TextEditingController(
    text: widget.session.fullName,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _business.dispose();
    _outlet.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_business.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _error = 'A business name and your name are required.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .createBusiness(
            businessName: _business.text.trim(),
            ownerName: _name.text.trim(),
            firstOutlet: _outlet.text.trim().isEmpty
                ? null
                : _outlet.text.trim(),
          );
      ref.invalidate(sessionProvider);
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Open a business',
      description:
          'You become an owner. If you later add a second owner, you are '
          'equal partners.',
      error: _error,
      children: <Widget>[
        AppTextField(
          label: 'Business name',
          controller: _business,
          placeholder: 'e.g. Shree Ganesh Traders',
          enabled: !_busy,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Space.md),
        AppTextField(
          label: 'First outlet (optional)',
          controller: _outlet,
          placeholder: 'e.g. Main Road',
          enabled: !_busy,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Space.md),
        AppTextField(
          label: 'Your full name',
          controller: _name,
          placeholder: 'e.g. Asha Patel',
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: Space.lg),
        ShadButton(
          width: double.infinity,
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : _submit,
          child: _BusyLabel(
            busy: _busy,
            label: _busy ? 'Opening business…' : 'Open business',
            color: ShadTheme.of(context).colorScheme.primaryForeground,
          ),
        ),
      ],
    );
  }
}

class _JoinCard extends ConsumerStatefulWidget {
  const _JoinCard({required this.session});

  final Session session;

  @override
  ConsumerState<_JoinCard> createState() => _JoinCardState();
}

class _JoinCardState extends ConsumerState<_JoinCard> {
  final TextEditingController _code = TextEditingController();
  late final TextEditingController _name = TextEditingController(
    text: widget.session.fullName,
  );
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _error = 'The key and your name are required.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });

    try {
      final JoinOutcome outcome = await ref
          .read(authRepositoryProvider)
          .redeemKey(code: _code.text.trim(), name: _name.text.trim());
      ref.invalidate(myJoinRequestsProvider);
      ref.invalidate(sessionProvider);
      if (mounted) {
        setState(
          () => _done =
              'Key accepted for ${outcome.businessName}. An owner there has to '
              'approve you.',
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return _Panel(
      title: 'Join with a key',
      description:
          'Ask an owner for a key. It works once, and an owner still approves '
          'you.',
      error: _error,
      children: <Widget>[
        AppTextField(
          label: 'Business key',
          controller: _code,
          placeholder: 'e.g. GS-OWNER-123',
          enabled: !_busy,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: Space.md),
        AppTextField(
          label: 'Your full name',
          controller: _name,
          placeholder: 'e.g. Asha Patel',
          enabled: !_busy,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: Space.lg),
        ShadButton.outline(
          width: double.infinity,
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : _submit,
          child: _BusyLabel(
            busy: _busy,
            label: _busy ? 'Redeeming key…' : 'Redeem key',
            color: theme.link,
          ),
        ),
        if (_done != null) ...<Widget>[
          const SizedBox(height: Space.sm),
          Semantics(
            liveRegion: true,
            child: Text(_done!, style: theme.tiny.copyWith(color: theme.link)),
          ),
        ],
      ],
    );
  }
}

/// A button label that shows a quiet pulse while its action is in flight.
class _BusyLabel extends StatelessWidget {
  const _BusyLabel({
    required this.busy,
    required this.label,
    required this.color,
  });

  final bool busy;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      fit: FlexFit.loose,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy) ...<Widget>[
              BusyDots(size: 4, color: color),
              const SizedBox(width: Space.sm),
            ],
            Text(label, maxLines: 1, softWrap: false),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.description,
    required this.error,
    required this.children,
  });

  final String title;
  final String description;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: title,
      subtitle: description,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ...children,
          if (error != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
