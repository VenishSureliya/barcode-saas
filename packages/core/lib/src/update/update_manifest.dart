/// The `latest.json` document a phone checks before offering an update.
///
/// The shape is fixed in `docs/RELEASING.md`: version code, version name, APK
/// URL, SHA-256, optional notes and an optional `releases` history. A
/// half-written or hostile manifest is rejected here, so the updater never
/// acts on something it cannot verify.
class UpdateManifest {
  const UpdateManifest({
    required this.versionName,
    required this.versionCode,
    required this.apkUrl,
    required this.sha256,
    this.notes = '',
    this.sizeBytes = 0,
    this.releases = const <ReleaseNote>[],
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
      releases: _releases(json['releases']),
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

  /// The notes of the recent releases, oldest first. Kept so a phone that
  /// skipped versions can be told what one install contains; manifests written
  /// before this existed simply carry none.
  final List<ReleaseNote> releases;

  bool isNewerThan(int installedCode) => versionCode > installedCode;

  /// Everything this APK contains that [installedCode] does not, newest first.
  ///
  /// The manifest's own version always participates, so an older manifest
  /// without a history still describes itself through [notes]. A tag ahead of
  /// this manifest (a release that never shipped) is left out: the APK on
  /// offer here cannot contain it.
  List<ReleaseNote> notesSince(int installedCode) {
    final Map<int, ReleaseNote> byCode = <int, ReleaseNote>{
      for (final ReleaseNote note in releases)
        if (note.versionCode <= versionCode) note.versionCode: note,
      if (notes.isNotEmpty)
        versionCode: ReleaseNote(
          versionName: versionName,
          versionCode: versionCode,
          notes: notes,
        ),
    };
    return byCode.values
        .where((ReleaseNote note) => note.versionCode > installedCode)
        .toList()
      ..sort(
        (ReleaseNote a, ReleaseNote b) =>
            b.versionCode.compareTo(a.versionCode),
      );
  }

  /// Empty when the manifest did not state a size, so the UI can skip it
  /// rather than print a misleading "0.0 MB".
  String get sizeLabel => sizeBytes <= 0
      ? ''
      : '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  /// A broken history entry is skipped, not fatal: the update itself is still
  /// valid even if one old release note is malformed.
  static List<ReleaseNote> _releases(Object? raw) {
    if (raw is! List) return const <ReleaseNote>[];
    final List<ReleaseNote> notes = <ReleaseNote>[];
    for (final Object? item in raw) {
      if (item is! Map<String, dynamic>) continue;
      try {
        notes.add(ReleaseNote.fromJson(item));
      } on FormatException {
        continue;
      }
    }
    notes.sort(
      (ReleaseNote a, ReleaseNote b) => a.versionCode.compareTo(b.versionCode),
    );
    return notes;
  }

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

/// What changed in one release, as written in its tag message.
class ReleaseNote {
  const ReleaseNote({
    required this.versionName,
    required this.versionCode,
    required this.notes,
  });

  factory ReleaseNote.fromJson(Map<String, dynamic> json) {
    final Object? code = json['versionCode'];
    final Object? name = json['versionName'];
    if (code is! int || code <= 0) {
      throw const FormatException('A release needs a positive versionCode.');
    }
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('A release needs a versionName.');
    }
    return ReleaseNote(
      versionName: name.trim(),
      versionCode: code,
      notes: json['notes'] is String ? (json['notes'] as String).trim() : '',
    );
  }

  final String versionName;
  final int versionCode;
  final String notes;

  String get label => '$versionName+$versionCode';
}
