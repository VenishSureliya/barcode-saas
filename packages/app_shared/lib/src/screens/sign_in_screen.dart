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
import '../widgets/ui/loading_trace.dart';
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
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  bool _creating = false;
  bool _busy = false;
  String? _emailError;
  String? _passwordError;
  String? _error;
  String? _notice;

  /// True while this form is collecting a second account. The account already
  /// signed in stays alive behind it until the new one takes over.
  bool get _adding => ref.read(addAccountProvider);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;

    final String email = _email.text.trim();
    final String password = _password.text;
    final String? emailError = !email.contains('@') || email.length < 5
        ? 'Enter a valid email address.'
        : null;
    final String? passwordError = password.length < 6
        ? 'Use at least 6 characters for the password.'
        : null;
    if (emailError != null || passwordError != null) {
      setState(() {
        _emailError = emailError;
        _passwordError = passwordError;
        _error = null;
        _notice = null;
      });
      (emailError != null ? _emailFocus : _passwordFocus).requestFocus();
      return;
    }

    setState(() {
      _busy = true;
      _emailError = null;
      _passwordError = null;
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
    _emailError = null;
    _passwordError = null;
    _error = null;
    _notice = null;
  });

  void _clearEmailError(String _) {
    if (_emailError != null || _error != null) {
      setState(() {
        _emailError = null;
        _error = null;
      });
    }
  }

  void _clearPasswordError(String _) {
    if (_passwordError != null || _error != null) {
      setState(() {
        _passwordError = null;
        _error = null;
      });
    }
  }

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
      emailFocus: _emailFocus,
      passwordFocus: _passwordFocus,
      emailError: _emailError,
      passwordError: _passwordError,
      creating: _creating,
      busy: _busy,
      adding: adding,
      current: current,
      error: _error,
      notice: _notice,
      onEmailChanged: _clearEmailError,
      onPasswordChanged: _clearPasswordError,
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
                    child: RevealGroup(child: Reveal(child: form)),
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
                        child: RevealGroup(child: Reveal(child: form)),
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
/// light, and the sentence that supports it.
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
        child: Reveal(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const SizedBox(width: 220, child: BrandMark(size: 38)),
              const Spacer(),
              Text(eyebrow, style: theme.eyebrow),
              const SizedBox(height: Space.md),
              Text(
                statement,
                style: theme.display.copyWith(
                  fontSize: 58,
                  height: 1.02,
                  letterSpacing: -2.4,
                ),
              ),
              const SizedBox(height: Space.xl),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Text(
                  body,
                  style: theme.lead.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                'Prices are business-wide. Stock is per outlet.',
                style: theme.tiny,
              ),
            ],
          ),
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
    required this.emailFocus,
    required this.passwordFocus,
    required this.emailError,
    required this.passwordError,
    required this.creating,
    required this.busy,
    required this.adding,
    required this.current,
    required this.error,
    required this.notice,
    required this.onEmailChanged,
    required this.onPasswordChanged,
    required this.onSubmit,
    required this.onToggleMode,
    required this.onCancelAdd,
  });

  final String heading;
  final String lead;
  final TextEditingController email;
  final TextEditingController password;
  final FocusNode emailFocus;
  final FocusNode passwordFocus;
  final String? emailError;
  final String? passwordError;
  final bool creating;
  final bool busy;
  final bool adding;
  final Account? current;
  final String? error;
  final String? notice;
  final ValueChanged<String> onEmailChanged;
  final ValueChanged<String> onPasswordChanged;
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
                      error: emailError,
                      child: ShadInput(
                        controller: email,
                        focusNode: emailFocus,
                        placeholder: const Text('you@shop.com'),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const <String>[AutofillHints.email],
                        enabled: !busy,
                        decoration: emailError == null
                            ? null
                            : const ShadDecoration(hasError: true),
                        onChanged: onEmailChanged,
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    _Field(
                      label: 'Password',
                      error: passwordError,
                      child: ShadInput(
                        controller: password,
                        focusNode: passwordFocus,
                        placeholder: const Text('At least 6 characters'),
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        autofillHints: creating
                            ? const <String>[AutofillHints.newPassword]
                            : const <String>[AutofillHints.password],
                        onChanged: onPasswordChanged,
                        onSubmitted: (_) => onSubmit(),
                        enabled: !busy,
                        decoration: passwordError == null
                            ? null
                            : const ShadDecoration(hasError: true),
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
                child: _BusyButtonLabel(
                  busy: busy,
                  label: busy
                      ? (creating ? 'Creating account…' : 'Signing in…')
                      : (creating ? 'Create account' : 'Sign in'),
                  color: theme.colorScheme.primaryForeground,
                ),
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

/// A button label with a quiet pulse while the action is in flight.
///
/// Built like [ButtonLabel]: one loose [Flexible] with a [FittedBox], so a
/// long busy sentence shrinks inside a phone-width button at 200 % text instead
/// of overflowing.
class _BusyButtonLabel extends StatelessWidget {
  const _BusyButtonLabel({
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

/// A label above a control, so the same spacing is used on every form.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child, this.error});

  final String label;
  final Widget child;
  final String? error;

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
        if (error case final String error) ...<Widget>[
          const SizedBox(height: Space.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: theme.body.copyWith(color: theme.dangerText),
            ),
          ),
        ],
      ],
    );
  }
}
