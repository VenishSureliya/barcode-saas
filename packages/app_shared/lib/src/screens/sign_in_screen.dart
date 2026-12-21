import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/auth_providers.dart';
import '../auth/auth_repository.dart';
import '../auth/linked_accounts.dart';
import '../auth/session.dart';
import '../feedback.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/app_surface.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/reveal.dart';

/// Email and password, the one door into the app.
///
/// Public sign-up stays enabled because staff need a login before they can
/// redeem an invite; a fresh account sees [OnboardingScreen] and nothing else
/// until it joins a shop.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _creating = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  /// True while this form is collecting a second account. The account already
  /// signed in stays alive behind it until the new one takes over.
  bool get _adding => ref.read(addAccountProvider);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;

    final String email = _email.text.trim();
    final String password = _password.text;
    if (!email.contains('@') || email.length < 5) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Use at least 6 characters for the password.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });

    final AuthRepository auth = ref.read(authRepositoryProvider);
    try {
      if (_creating) {
        final bool signedIn = await auth.signUp(
          email: email,
          password: password,
        );
        if (!signedIn && mounted) {
          setState(() {
            _creating = false;
            _notice =
                'Account created. Open the link we emailed you, then sign in.';
          });
        }
      } else {
        await auth.signIn(email: email, password: password);
      }
      // Success is not handled here: the gate listens to the session and
      // swaps the screen out from under this widget. A second account is the
      // exception - the flag has to come down so the gate shows its app.
      if (_adding && mounted) {
        ref.read(addAccountProvider.notifier).cancel();
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleMode() => setState(() {
    _creating = !_creating;
    _error = null;
    _notice = null;
  });

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool adding = ref.watch(addAccountProvider);
    final Account? current = ref.watch(accountProvider).value;

    final String heading = adding
        ? 'Add an account'
        : _creating
        ? 'Create an account'
        : 'Sign in';
    final String lead = adding
        ? '${current?.email ?? 'The current account'} stays signed in on this '
              'device.'
        : _creating
        ? 'You will pick or join a shop next.'
        : 'Welcome back. Sign in to your shop.';

    final Widget form = _SignInForm(
      heading: heading,
      lead: lead,
      email: _email,
      password: _password,
      creating: _creating,
      busy: _busy,
      adding: adding,
      current: current,
      error: _error,
      notice: _notice,
      onSubmit: _submit,
      onToggleMode: _toggleMode,
      onCancelAdd: () => ref.read(addAccountProvider.notifier).cancel(),
    );

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // A laptop or a monitor gets the editorial split: the sentence that
            // says what the product is on the left, the door on the right. A
            // phone gets the door on its own, because a cover it has to scroll
            // past is a delay, not a welcome.
            final bool wide =
                constraints.maxWidth >= 960 && constraints.maxHeight >= 640;

            if (!wide) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Space.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: RevealGroup(child: form),
                  ),
                ),
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  flex: 6,
                  child: _Cover(
                    eyebrow: adding ? 'Another shop, same device' : 'GStock',
                    statement: adding
                        ? 'Signed in twice,\nkept apart.'
                        : 'Every sale, every outlet,\none ledger.',
                    body: adding
                        ? 'The account you opened first keeps its session. '
                              'Switch between them from the account menu.'
                        : 'Revenue, margin and stock in one place - for the '
                              'owner at the desk and the employee at the till.',
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.huge,
                        vertical: Space.xxl,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: RevealGroup(child: form),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The left half of a wide sign-in: a masthead, a statement set large and
/// light, and one rule under it.
class _Cover extends StatelessWidget {
  const _Cover({
    required this.eyebrow,
    required this.statement,
    required this.body,
  });

  final String eyebrow;
  final String statement;
  final String body;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(64, 56, 48, 48),
      child: RevealGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Reveal(
              child: SizedBox(width: 220, child: BrandMark(size: 38)),
            ),
            const Spacer(),
            Reveal(order: 1, child: Text(eyebrow, style: theme.eyebrow)),
            const SizedBox(height: Space.md),
            Reveal(
              order: 2,
              child: Text(
                statement,
                style: theme.display.copyWith(
                  fontSize: 58,
                  height: 1.02,
                  letterSpacing: -2.4,
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            Reveal(
              order: 3,
              child: RuleReveal(
                width: 72,
                color: theme.colorScheme.primary,
                order: 3,
              ),
            ),
            const SizedBox(height: Space.lg),
            Reveal(
              order: 4,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Text(
                  body,
                  style: theme.lead.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
            ),
            const Spacer(),
            Reveal(
              order: 5,
              child: Text(
                'Prices are business-wide. Stock is per outlet.',
                style: theme.tiny,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The form itself, shared by the narrow and wide layouts.
class _SignInForm extends StatelessWidget {
  const _SignInForm({
    required this.heading,
    required this.lead,
    required this.email,
    required this.password,
    required this.creating,
    required this.busy,
    required this.adding,
    required this.current,
    required this.error,
    required this.notice,
    required this.onSubmit,
    required this.onToggleMode,
    required this.onCancelAdd,
  });

  final String heading;
  final String lead;
  final TextEditingController email;
  final TextEditingController password;
  final bool creating;
  final bool busy;
  final bool adding;
  final Account? current;
  final String? error;
  final String? notice;
  final Future<void> Function() onSubmit;
  final VoidCallback onToggleMode;
  final VoidCallback onCancelAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppSurface(
          padding: const EdgeInsets.fromLTRB(26, 26, 26, 24),
          radius: AppTheme.dialogRadius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  heading,
                  style: theme.pageTitle.copyWith(fontSize: 29),
                ),
              ),
              const SizedBox(height: Space.xs),
              Text(lead, style: theme.muted),
              const SizedBox(height: Space.xl),
              AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _Field(
                      label: 'Email',
                      child: ShadInput(
                        controller: email,
                        placeholder: const Text('you@shop.com'),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const <String>[AutofillHints.email],
                        enabled: !busy,
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    _Field(
                      label: 'Password',
                      child: ShadInput(
                        controller: password,
                        placeholder: const Text('At least 6 characters'),
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        autofillHints: creating
                            ? const <String>[AutofillHints.newPassword]
                            : const <String>[AutofillHints.password],
                        onSubmitted: (_) => onSubmit(),
                        enabled: !busy,
                      ),
                    ),
                  ],
                ),
              ),
              if (error != null) ...<Widget>[
                const SizedBox(height: Space.md),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: theme.body.copyWith(color: theme.dangerText),
                  ),
                ),
              ],
              if (notice != null) ...<Widget>[
                const SizedBox(height: Space.md),
                Semantics(
                  liveRegion: true,
                  child: Text(notice!, style: theme.body),
                ),
              ],
              const SizedBox(height: Space.xl),
              ShadButton(
                width: double.infinity,
                height: 48,
                enabled: !busy,
                onPressed: busy ? null : onSubmit,
                child: ButtonLabel(creating ? 'Create account' : 'Sign in'),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    creating ? 'Already have an account?' : 'New here?',
                    style: theme.muted,
                  ),
                  ShadButton.link(
                    enabled: !busy,
                    onPressed: busy ? null : onToggleMode,
                    foregroundColor: theme.link,
                    height: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.sm,
                      vertical: Space.sm,
                    ),
                    child: ButtonLabel(
                      creating ? 'Sign in' : 'Create an account',
                    ),
                  ),
                ],
              ),
              if (adding) ...<Widget>[
                const SizedBox(height: Space.xs),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    ShadButton.link(
                      enabled: !busy,
                      onPressed: busy ? null : onCancelAdd,
                      foregroundColor: theme.link,
                      height: 48,
                      leading: const Icon(LucideIcons.arrowLeft, size: 15),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.sm,
                        vertical: Space.sm,
                      ),
                      child: ButtonLabel(
                        'Back to ${current?.email ?? 'the app'}',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A label above a control, so the same spacing is used on every form.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // The field itself now carries this words for a screen reader; leaving
        // the visual label in the tree would announce it twice.
        ExcludeSemantics(child: Text(label, style: theme.tiny)),
        const SizedBox(height: Space.xs + 2),
        FieldSemantics(label: label, child: child),
      ],
    );
  }
}
