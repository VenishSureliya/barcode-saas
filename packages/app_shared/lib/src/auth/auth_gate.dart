import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../providers/app_providers.dart';
import '../screens/developer_console_screen.dart';
import '../screens/onboarding_screen.dart';
import '../screens/sign_in_screen.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/reveal.dart';
import 'auth_providers.dart';
import 'linked_accounts.dart';
import 'session.dart';

/// Decides what the app shows: sign in, onboarding, the business, or the
/// developer interface.
///
/// One place, five states. Nothing below this widget needs to know whether a
/// session exists, and the gate itself never touches Supabase - it only reads
/// providers, which is what makes it testable with overrides.
///
/// The developer console is guarded here as well as in the database. A stale
/// `#console` link, or an account that is not a platform admin, must never draw
/// it - and an admin with no shop of their own lands on it instead of the
/// onboarding form, because adding a business is not what that account is for.
class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({this.startupLocation, super.key});

  /// The address the browser opened, captured before the first frame.
  ///
  /// A signed-out app still mounts a Navigator of its own, which reports `/` to
  /// the engine and would otherwise overwrite a pasted link before the
  /// signed-in router exists. The entry point reads the address in `main()`,
  /// where it is still the one the person asked for, and hands it down here.
  /// Null on a platform that has no address (a phone launching from an icon).
  final String? startupLocation;

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  bool _closingConsole = false;

  @override
  Widget build(BuildContext context) {
    // Keeping the vault alive records every sign-in and every rotated token,
    // so the switcher can list accounts without reading on open.
    ref.watch(linkedAccountsProvider);

    return ref
        .watch(accountProvider)
        .when(
          loading: () => const _Splash(label: 'Checking your session'),
          error: (Object error, StackTrace stack) => _Broken(
            message: '$error',
            onRetry: () => ref.invalidate(accountProvider),
          ),
          data: (Account? account) {
            if (ref.watch(switchingAccountProvider)) {
              return const _Splash(label: 'Switching account');
            }
            if (account == null) return const SignInScreen();
            // A second account is collected over the live one; the form takes
            // the whole screen until it succeeds or is dismissed.
            if (ref.watch(addAccountProvider)) return const SignInScreen();
            return ref
                .watch(sessionProvider)
                .when(
                  loading: () =>
                      const _Splash(label: 'Loading your businesses'),
                  error: (Object error, StackTrace stack) => _Broken(
                    message: '$error',
                    onRetry: () => ref.invalidate(sessionProvider),
                  ),
                  data: (Session? session) {
                    if (session == null) {
                      return const _Splash(label: 'Loading your businesses');
                    }
                    return _signedIn(session);
                  },
                );
          },
        );
  }

  Widget _signedIn(Session session) {
    final AsyncValue<bool> admin = ref.watch(amIPlatformAdminProvider);
    final bool isAdmin = admin.value ?? false;
    final bool requested = ref.watch(developerConsoleProvider);

    final bool wantsConsole = requested || (isAdmin && !session.hasBusiness);
    if (wantsConsole) {
      if (admin.isLoading) return const _Splash(label: 'Checking your access');
      if (isAdmin) return DeveloperConsoleScreen(session: session);

      // Not a developer: fall back to the app and clear the request, so a
      // bookmarked console address does not reopen on the next rebuild.
      _closeConsoleSoon();
      return _businessApp(session);
    }

    return _businessApp(session);
  }

  Widget _businessApp(Session session) {
    final Membership? member = ref.watch(currentMembershipProvider);
    if (member == null) return OnboardingScreen(session: session);
    return AppShell(
      session: session,
      member: member,
      startupLocation: widget.startupLocation,
    );
  }

  void _closeConsoleSoon() {
    if (_closingConsole) return;
    _closingConsole = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _closingConsole = false;
      if (mounted) ref.read(developerConsoleProvider.notifier).close();
    });
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: Center(
        child: RevealGroup(
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Reveal(
                  child: SizedBox(width: 190, child: BrandMark(size: 40)),
                ),
                const SizedBox(height: Space.xl),
                // A rule draws across the page, then the sentence arrives: the
                // splash reads as the app turning over a new page rather than
                // as a progress bar that never reaches the end.
                Reveal(
                  order: 1,
                  child: RuleReveal(
                    width: 64,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: Space.lg),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Broken extends StatelessWidget {
  const _Broken({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(LucideIcons.plugZap, size: 26, color: theme.dangerText),
                const SizedBox(height: Space.md),
                Semantics(
                  header: true,
                  child: Text('Cannot start the app', style: theme.cardTitle),
                ),
                const SizedBox(height: Space.xs),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: theme.muted,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: Space.lg),
                ShadButton.outline(
                  height: 48,
                  onPressed: onRetry,
                  child: const ButtonLabel('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
