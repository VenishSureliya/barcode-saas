/// Runtime configuration, supplied at build time with `--dart-define`.
///
/// Keeping this in one place means no target ever hard-codes an endpoint:
/// `flutter build web --dart-define=SUPABASE_URL=https://xxxx.supabase.co`
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.appVersion,
    required this.buildNumber,
    this.updateManifestUrl = '',
    this.supabaseUrl = '',
    this.supabasePublishableKey = '',
  });

  /// Reads values injected by the build; safe defaults for local development.
  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://localhost:8080',
    ),
    appVersion: String.fromEnvironment('APP_VERSION', defaultValue: '0.1.0'),
    buildNumber: String.fromEnvironment('BUILD_NUMBER', defaultValue: '1'),
    updateManifestUrl: String.fromEnvironment('UPDATE_MANIFEST_URL'),
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabasePublishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String apiBaseUrl;
  final String appVersion;
  final String buildNumber;

  /// Tier-2 update endpoint: `latest.json` next to the APK. Empty until a
  /// release pipeline publishes one, which is why the app offers no update
  /// button in a local build.
  final String updateManifestUrl;

  /// Project URL, e.g. `https://abcd1234.supabase.co`.
  final String supabaseUrl;

  /// Publishable key (`sb_publishable_...`). Public by design: it ships inside
  /// the app, and Row Level Security decides what it can reach.
  final String supabasePublishableKey;

  bool get isProduction => apiBaseUrl.startsWith('https://');

  /// False when the build was made without credentials, which a plain
  /// `flutter run` is. The app says so instead of throwing at startup.
  bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  /// False in a build that carries no `latest.json` address.
  bool get hasUpdater => updateManifestUrl.isNotEmpty;

  String get versionLabel => '$appVersion+$buildNumber';
}
