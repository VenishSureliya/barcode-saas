import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/auth_providers.dart';
import '../auth/auth_repository.dart';
import '../auth/session.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/field_semantics.dart';

/// Shown once, between creating a login and belonging to a shop.
///
/// Two ways in: start a shop (you become its owner) or redeem a code from
/// someone who already has one. Both paths end in the same place - the gate
/// re-reads the membership and swaps in the dashboard.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Account? account = ref.watch(accountProvider).value;

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const BrandMark(),
                  const SizedBox(height: Space.xl),
                  Semantics(
                    header: true,
                    child: Text('One more step', style: theme.pageTitle),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Signed in as ${account?.email ?? 'this account'}, but not '
                    'part of a shop yet. Create one, or join with an invite '
                    'code.',
                    style: theme.muted,
                  ),
                  const SizedBox(height: Space.lg),
                  const _CreateShopCard(),
                  const SizedBox(height: Space.md),
                  const _JoinShopCard(),
                  const SizedBox(height: Space.md),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text('Wrong account?', style: theme.muted),
                      ShadButton.link(
                        onPressed: () =>
                            ref.read(authRepositoryProvider).signOut(),
                        foregroundColor: theme.link,
                        height: 48,
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                          vertical: Space.sm,
                        ),
                        child: const ButtonLabel('Sign out'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreateShopCard extends ConsumerStatefulWidget {
  const _CreateShopCard();

  @override
  ConsumerState<_CreateShopCard> createState() => _CreateShopCardState();
}

class _CreateShopCardState extends ConsumerState<_CreateShopCard> {
  final TextEditingController _shop = TextEditingController();
  final TextEditingController _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _shop.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_shop.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _error = 'Both fields are required.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .createOrg(shopName: _shop.text.trim(), ownerName: _name.text.trim());
      ref.invalidate(membershipProvider);
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Start your shop',
      description: 'You become the owner and can invite your staff.',
      error: _error,
      children: <Widget>[
        FieldSemantics(
          label: 'Shop name',
          child: ShadInput(
            controller: _shop,
            placeholder: const Text('Shop name'),
            enabled: !_busy,
          ),
        ),
        const SizedBox(height: Space.sm),
        FieldSemantics(
          label: 'Your full name',
          child: ShadInput(
            controller: _name,
            placeholder: const Text('Your full name'),
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: Space.md),
        ShadButton(
          width: double.infinity,
          height: 48,
          onPressed: _busy ? null : _submit,
          child: const ButtonLabel('Create shop'),
        ),
      ],
    );
  }
}

class _JoinShopCard extends ConsumerStatefulWidget {
  const _JoinShopCard();

  @override
  ConsumerState<_JoinShopCard> createState() => _JoinShopCardState();
}

class _JoinShopCardState extends ConsumerState<_JoinShopCard> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty || _name.text.trim().isEmpty) {
      setState(() => _error = 'Both fields are required.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .claimInvite(code: _code.text.trim(), name: _name.text.trim());
      ref.invalidate(membershipProvider);
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      title: 'Join a shop',
      description: 'Ask the owner for a code. It works once.',
      error: _error,
      children: <Widget>[
        FieldSemantics(
          label: 'Invite code',
          child: ShadInput(
            controller: _code,
            placeholder: const Text('Invite code'),
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
          ),
        ),
        const SizedBox(height: Space.sm),
        FieldSemantics(
          label: 'Your full name',
          child: ShadInput(
            controller: _name,
            placeholder: const Text('Your full name'),
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: Space.md),
        ShadButton.outline(
          width: double.infinity,
          height: 48,
          onPressed: _busy ? null : _submit,
          child: const ButtonLabel('Join shop'),
        ),
      ],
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
