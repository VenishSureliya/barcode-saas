import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../screens/onboarding_screen.dart';
import '../screens/sign_in_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/brand_mark.dart';
import '../widgets/ui/button_label.dart';
import 'auth_providers.dart';
import 'session.dart';

/// Decides what the app shows: sign in, join a shop, or the dashboard.
///
/// Three states, one place. Nothing below this widget needs to know whether a
/// session exists, and the gate itself never touches Supabase - it only reads
/// the two auth providers, which is what makes it testable with overrides.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(accountProvider)
        .when(
          loading: () => const _Splash(label: 'Checking your session'),
          error: (Object error, StackTrace stack) => _Broken(
            message: '$error',
            onRetry: () => ref.invalidate(accountProvider),
          ),
          data: (Account? account) {
            if (account == null) return const SignInScreen();
            return ref
                .watch(membershipProvider)
                .when(
                  loading: () => const _Splash(label: 'Loading your shop'),
                  error: (Object error, StackTrace stack) => _Broken(
                    message: '$error',
                    onRetry: () => ref.invalidate(membershipProvider),
                  ),
                  data: (Membership? member) => member == null
                      ? const OnboardingScreen()
                      : AppShell(member: member),
                );
          },
        );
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(width: 180, child: BrandMark()),
            const SizedBox(height: Space.xl),
            const SizedBox(
              width: 180,
              child: ShadProgress(
                value: null,
                minHeight: 4,
                semanticsLabel: 'Loading',
              ),
            ),
            const SizedBox(height: Space.md),
            Semantics(liveRegion: true, child: Text(label, style: theme.tiny)),
          ],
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
