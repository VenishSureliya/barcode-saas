import 'package:app_core/app_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart' as shorebird;

import '../providers/app_providers.dart';
import 'app_installer.dart';

/// What Shorebird knows about the small Dart patch for this release.
enum PatchStatus {
  /// Not a Shorebird release, or the updater could not be read.
  unavailable,

  /// Running the newest patch already.
  upToDate,

  /// A patch exists and can be downloaded.
  available,

  /// A patch is downloaded and will run after the app is restarted.
  restartRequired,
}

/// The Dart-patch half of updating: a small download that needs only a
/// restart instead of a full APK install.
///
/// Faked in tests so the controller never needs Shorebird or a device.
abstract interface class PatchUpdater {
  bool get isAvailable;

  Future<PatchStatus> check();

  /// Downloads and stages the newest patch for the next launch.
  Future<void> download();
}

/// The real updater, backed by the Shorebird engine inside a release build.
class ShorebirdPatchUpdater implements PatchUpdater {
  ShorebirdPatchUpdater({shorebird.ShorebirdUpdater? updater})
    : _updater = updater ?? shorebird.ShorebirdUpdater();

  final shorebird.ShorebirdUpdater _updater;

  @override
  bool get isAvailable {
    try {
      return _updater.isAvailable;
    } on Object {
      return false;
    }
  }

  @override
  Future<PatchStatus> check() async {
    if (!isAvailable) return PatchStatus.unavailable;
    try {
      final shorebird.UpdateStatus status = await _updater.checkForUpdate();
      return switch (status) {
        shorebird.UpdateStatus.outdated => PatchStatus.available,
        shorebird.UpdateStatus.restartRequired => PatchStatus.restartRequired,
        shorebird.UpdateStatus.upToDate => PatchStatus.upToDate,
        shorebird.UpdateStatus.unavailable => PatchStatus.unavailable,
      };
    } on Object {
      // A check that fails (offline, for example) is not a reason to block the
      // app; it behaves as if no patch were waiting.
      return PatchStatus.unavailable;
    }
  }

  @override
  Future<void> download() async {
    if (!isAvailable) return;
    try {
      await _updater.update();
    } on shorebird.UpdateException catch (error) {
      throw UpdateFailure(error.message);
    } on Object {
      throw const UpdateFailure('The update could not be downloaded.');
    }
  }
}

/// Available only on a native Android release that carries the updater config.
final Provider<PatchUpdater?> patchUpdaterProvider = Provider<PatchUpdater?>((
  Ref ref,
) {
  final AppConfig config = ref.watch(appConfigProvider);
  if (!config.hasUpdater ||
      !kReleaseMode ||
      kIsWeb ||
      !AndroidInstaller.isSupported) {
    return null;
  }
  return ShorebirdPatchUpdater();
});
