import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/session_storage.dart';
import 'theme/app_theme.dart';

/// Starts the Supabase client from build-time config.
///
/// Returns false when the build carries no credentials, which a plain
/// `flutter run` does not. The app then explains itself instead of throwing an
/// assertion the first time a screen asks for data.
Future<bool> startBackend() async {
  final AppConfig config = AppConfig.fromEnvironment();
  if (!config.hasBackend) return false;

  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabasePublishableKey,
    // The session token is the only long-lived secret this app holds. On a
    // phone it goes to the Keystore; see session_storage.dart for why the web
    // build keeps the SDK default instead.
    authOptions: FlutterAuthClientOptions(
      localStorage: platformSessionStorage(config.supabaseUrl),
    ),
  );
  return true;
}

/// Shown when [startBackend] had nothing to work with.
class BackendMissingScreen extends StatelessWidget {
  const BackendMissingScreen({super.key});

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
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      'Backend not configured',
                      style: theme.pageTitle,
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'This build has no Supabase credentials, so nobody can sign in. '
                    'Pass them at build time:',
                    style: theme.muted,
                  ),
                  const SizedBox(height: Space.lg),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.muted,
                      borderRadius: theme.radius,
                    ),
                    // Values are placeholders: the real URL and the
                    // 50-character key have no wrapping point, so they would
                    // break mid-word on a phone.
                    child: Text(
                      'flutter run \\\n'
                      '  --dart-define=SUPABASE_URL=<url> \\\n'
                      '  --dart-define=SUPABASE_PUBLISHABLE_KEY=<key>',
                      style: theme.tiny.copyWith(height: 1.55),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    'Both values are in the Supabase dashboard, under project '
                    'settings.',
                    style: theme.tiny,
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
