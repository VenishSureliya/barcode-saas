/// The `latest.json` document a phone checks before offering an update.
///
/// The shape is fixed in `docs/RELEASING.md`: version code, version name, APK
/// URL, SHA-256 and optional notes. A half-written or hostile manifest is
/// rejected here, so the updater never acts on something it cannot verify.
class UpdateManifest {
  const UpdateManifest({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    this.notes = '',
    this.sizeBytes = 0,
  });

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final Uri apk = Uri.parse(_text(json, 'apkUrl'));
    if (apk.scheme != 'https') {
      throw const FormatException('apkUrl must be an https address.');
    }

    final String sha = _text(json, 'sha256').toLowerCase();
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha)) {
      throw const FormatException('sha256 must be 64 hex characters.');
    }

    return UpdateManifest(
      versionName: _text(json, 'versionName'),
      versionCode: _positiveInt(json, 'versionCode'),
      apkUrl: apk.toString(),
      sha256: sha,
      notes: (json['notes'] as String?)?.trim() ?? '',
      sizeBytes: json['sizeBytes'] is int ? json['sizeBytes'] as int : 0,
    );
  }

  final String versionName;

  /// Android compares this, not [versionName]: `0.1.0+4` beats `0.1.0+3`
  /// even when the semantic version never moved.
  final int versionCode;
  final String apkUrl;
  final String sha256;
  final String notes;
  final int sizeBytes;

  bool isNewerThan(int installedCode) => versionCode > installedCode;

  /// Empty when the manifest did not state a size, so the UI can skip it
  /// rather than print a misleading "0.0 MB".
  String get sizeLabel => sizeBytes <= 0
      ? ''
      : '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  static String _text(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
    throw FormatException('latest.json is missing "$key".');
  }

  static int _positiveInt(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    if (value is int && value > 0) return value;
    throw FormatException('latest.json needs a positive "$key".');
  }
}
