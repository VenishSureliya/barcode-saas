/// Runtime configuration, supplied at build time with `--dart-define`.
///
/// Keeping this in one place means no target ever hard-codes an endpoint:
/// `flutter build web --dart-define=API_BASE_URL=https://api.example.com`
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.appVersion,
    required this.buildNumber,
    this.updateManifestUrl,
  });

  /// Reads values injected by the build; safe defaults for local development.
  factory AppConfig.fromEnvironment() => const AppConfig(
        apiBaseUrl: String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'http://localhost:8080',
        ),
        appVersion: String.fromEnvironment('APP_VERSION', defaultValue: '0.1.0'),
        buildNumber: String.fromEnvironment('BUILD_NUMBER', defaultValue: '1'),
        updateManifestUrl: String.fromEnvironment(
          'UPDATE_MANIFEST_URL',
          defaultValue: 'https://example.invalid/api/app/version',
        ),
      );

  final String apiBaseUrl;
  final String appVersion;
  final String buildNumber;

  /// Tier-2 update endpoint (self-hosted APK). Unused until configured.
  final String? updateManifestUrl;

  bool get isProduction => apiBaseUrl.startsWith('https://');

  String get versionLabel => '$appVersion+$buildNumber';
}
