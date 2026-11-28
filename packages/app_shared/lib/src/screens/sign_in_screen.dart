import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/auth_providers.dart';
import '../auth/auth_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_mark.dart';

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
      // swaps the screen out from under this widget.
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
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

    return ColoredBox(
      color: theme.colorScheme.background,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const BrandMark(),
                  const SizedBox(height: Space.xl),
                  Text(
                    _creating ? 'Create an account' : 'Sign in',
                    style: theme.pageTitle,
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    _creating
                        ? 'You will pick or join a shop next.'
                        : 'Welcome back. Sign in to your shop.',
                    style: theme.muted,
                  ),
                  const SizedBox(height: Space.lg),
                  _Field(
                    label: 'Email',
                    child: ShadInput(
                      controller: _email,
                      placeholder: const Text('you@shop.com'),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enabled: !_busy,
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  _Field(
                    label: 'Password',
                    child: ShadInput(
                      controller: _password,
                      placeholder: const Text('At least 6 characters'),
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      enabled: !_busy,
                    ),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: Space.md),
                    Text(
                      _error!,
                      style: theme.body.copyWith(
                        color: theme.colorScheme.destructive,
                      ),
                    ),
                  ],
                  if (_notice != null) ...<Widget>[
                    const SizedBox(height: Space.md),
                    Text(_notice!, style: theme.body),
                  ],
                  const SizedBox(height: Space.lg),
                  ShadButton(
                    width: double.infinity,
                    onPressed: _busy ? null : _submit,
                    child: Text(_creating ? 'Create account' : 'Sign in'),
                  ),
                  const SizedBox(height: Space.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        _creating ? 'Already have an account?' : 'New here?',
                        style: theme.muted,
                      ),
                      GestureDetector(
                        onTap: _busy ? null : _toggleMode,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Text(
                            _creating ? ' Sign in' : ' Create an account',
                            style: theme.bodyStrong.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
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
        Text(label, style: theme.tiny),
        const SizedBox(height: Space.xs + 2),
        child,
      ],
    );
  }
}
