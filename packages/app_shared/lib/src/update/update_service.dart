import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../providers/app_providers.dart';
import 'app_installer.dart';
import 'network_guard.dart';
import 'patch_updater.dart';
import 'restart_app.dart';

/// One check: what is installed now, and the newer manifest if there is one.
class UpdateCheck {
  const UpdateCheck({required this.current, this.latest});

  final InstalledVersion current;
  final UpdateManifest? latest;
}

/// Fetches `latest.json`, downloads the APK it names, and asks Android to
/// install it. Deliberately has no Riverpod in it, so it is unit-testable.
class UpdateService {
  UpdateService({
    required this.installer,
    required this.manifestUrl,
    http.Client? client,
  }) {
    _client = client ?? http.Client();
    _downloader = UpdateDownloader(client: _client);
  }

  final AppInstaller installer;
  final String manifestUrl;
  late final http.Client _client;
  late final UpdateDownloader _downloader;

  void close() => _client.close();

  Future<UpdateCheck> check() async {
    final InstalledVersion current = await installer.current();

    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse(manifestUrl),
        headers: const <String, String>{'cache-control': 'no-cache'},
      );
    } on Exception {
      throw const UpdateFailure(
        'Cannot reach the update server. Check your connection.',
      );
    }

    // A project with nothing published yet is not an error.
    if (response.statusCode == 404) return UpdateCheck(current: current);
    if (response.statusCode != 200) {
      throw UpdateFailure('The update server answered ${response.statusCode}.');
    }

    final UpdateManifest latest;
    try {
      final Object? body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) throw const FormatException('object');
      latest = UpdateManifest.fromJson(body);
    } on FormatException {
      throw const UpdateFailure(
        'That update file is not valid, so it was ignored.',
      );
    }

    return UpdateCheck(
      current: current,
      latest: latest.isNewerThan(current.code) ? latest : null,
    );
  }

  Future<String> download(
    UpdateManifest manifest, {
    void Function(double progress)? onProgress,
  }) async {
    final String directory = await installer.cacheDirectory();
    return _downloader.download(
      manifest,
      directory: directory,
      onProgress: onProgress,
    );
  }

  Future<InstallOutcome> install(String apkPath) => installer.install(apkPath);
}

enum UpdatePhase {
  /// Not an Android build, or built without a `latest.json` address.
  unsupported,
  idle,
  checking,
  upToDate,
  available,
  downloading,

  /// Downloaded and verified, waiting for the person to tap Install.
  ready,
  installing,

  /// A small Dart patch is staged and will run on the next launch.
  restartRequired,
  failed,
}

class UpdateStatus {
  const UpdateStatus({
    required this.phase,
    this.current,
    this.manifest,
    this.progress = 0,
    this.message,
    this.background = false,
    this.patch = false,
  });

  final UpdatePhase phase;
  final InstalledVersion? current;
  final UpdateManifest? manifest;
  final double progress;
  final String? message;

  /// True while the APK is being fetched ahead of the person's tap, so the
  /// wording can promise that nothing is being held up.
  final bool background;

  /// True when the waiting update is a Shorebird Dart patch rather than a full
  /// APK install. A patch needs only a restart, never Android's installer.
  final bool patch;

  bool get isBusy =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;
}

final Provider<UpdateService?> updateServiceProvider = Provider<UpdateService?>(
  (Ref ref) {
    final AppConfig config = ref.watch(appConfigProvider);
    if (!config.hasUpdater || !AndroidInstaller.isSupported) return null;

    final UpdateService service = UpdateService(
      installer: const AndroidInstaller(),
      manifestUrl: config.updateManifestUrl,
    );
    ref.onDispose(service.close);
    return service;
  },
);

final NotifierProvider<UpdateController, UpdateStatus> updateStatusProvider =
    NotifierProvider<UpdateController, UpdateStatus>(UpdateController.new);

/// Whether a background download may run. Injected so a test can answer
/// "Wi-Fi" or "mobile data" without touching the host's interfaces.
final Provider<Future<bool> Function()> onWifiProvider =
    Provider<Future<bool> Function()>((Ref ref) => isOnUnmeteredLink);

/// How long the controller waits between reads while a patch download is
/// handed off to the updater. Overridable so tests need not sleep.
final Provider<Duration> patchPollIntervalProvider = Provider<Duration>(
  (Ref ref) => const Duration(milliseconds: 400),
);

/// Closes the app after a patch is staged. The next launch cold-starts into
/// the new patch; injected so tests do not terminate the test process.
final Provider<Future<void> Function()> restartAppProvider =
    Provider<Future<void> Function()>((Ref ref) => restartApp);

class UpdateController extends Notifier<UpdateStatus> {
  /// Set when Android sent the person to grant install permission. Coming back
  /// to the app retries automatically with the same file, so the grant is the
  /// only tap the person has to make.
  String? _pendingPath;

  /// The APK this session already downloaded and verified, and its version.
  String? _readyPath;
  int? _readyCode;

  @override
  UpdateStatus build() {
    final bool supported =
        ref.watch(updateServiceProvider) != null ||
        ref.watch(patchUpdaterProvider) != null;
    return UpdateStatus(
      phase: supported ? UpdatePhase.idle : UpdatePhase.unsupported,
    );
  }

  UpdateService? get _service => ref.read(updateServiceProvider);
  PatchUpdater? get _patches => ref.read(patchUpdaterProvider);

  Future<void> check() async {
    final UpdateService? service = _service;
    final PatchUpdater? patches = _patches;
    if (service == null && patches == null) {
      state = const UpdateStatus(phase: UpdatePhase.unsupported);
      return;
    }
    if (state.isBusy) return;

    state = UpdateStatus(
      phase: UpdatePhase.checking,
      current: state.current,
      patch: state.patch,
    );

    InstalledVersion? current = state.current;
    UpdateManifest? manifest;
    String? serviceError;

    if (service != null) {
      try {
        final UpdateCheck result = await service.check();
        current = result.current;
        manifest = result.latest;
      } on UpdateFailure catch (failure) {
        serviceError = failure.message;
      } on MissingPluginException {
        serviceError = 'This build has no updater channel, so it cannot check.';
      } on PlatformException catch (failure) {
        serviceError = failure.message ?? 'Android could not read the version.';
      }
    }

    // A newer APK means native code changed; that install comes before any
    // patch, because a patch cannot change native code.
    if (manifest != null) {
      if (_readyPath != null && _readyCode == manifest.versionCode) {
        state = UpdateStatus(
          phase: UpdatePhase.ready,
          current: current,
          manifest: manifest,
          progress: 1,
        );
        return;
      }
      state = UpdateStatus(
        phase: UpdatePhase.available,
        current: current,
        manifest: manifest,
      );
      // Fetch it now if the link is free, so the person's tap goes straight to
      // Android's installer. On mobile data this waits for the tap instead.
      unawaited(prefetch());
      return;
    }

    // No full APK is owed; ask Shorebird for a small Dart patch. Most Dart/UI
    // changes arrive here, so the counter only restarts the app, never
    // reinstalls it.
    if (patches != null) {
      final PatchStatus patch = await patches.check();
      if (patch == PatchStatus.restartRequired) {
        state = UpdateStatus(
          phase: UpdatePhase.restartRequired,
          current: current,
          patch: true,
          progress: 1,
        );
        return;
      }
      if (patch == PatchStatus.available) {
        state = UpdateStatus(
          phase: UpdatePhase.available,
          current: current,
          patch: true,
          message:
              'A small update is ready. Download it and restart GStock; '
              'nothing is reinstalled.',
        );
        return;
      }
    }

    if (serviceError != null) {
      state = UpdateStatus(
        phase: UpdatePhase.failed,
        current: current,
        manifest: state.manifest,
        message: serviceError,
      );
      return;
    }

    _readyPath = null;
    _readyCode = null;
    state = UpdateStatus(phase: UpdatePhase.upToDate, current: current);
  }

  /// Downloads the pending APK ahead of the tap, but only on an unmetered
  /// link. Safe to call whenever: it does nothing unless an update is waiting
  /// and nothing of the same version is ready.
  Future<void> prefetch() async {
    final UpdateService? service = _service;
    final UpdateManifest? manifest = state.manifest;
    if (service == null || manifest == null || state.patch) return;
    if (state.phase != UpdatePhase.available) return;
    if (_readyPath != null && _readyCode == manifest.versionCode) return;

    if (!await ref.read(onWifiProvider)()) return;
    if (!ref.mounted) return;
    if (state.phase != UpdatePhase.available ||
        state.manifest?.versionCode != manifest.versionCode) {
      return;
    }

    state = UpdateStatus(
      phase: UpdatePhase.downloading,
      current: state.current,
      manifest: manifest,
      background: true,
    );
    try {
      final String path = await service.download(
        manifest,
        onProgress: (double progress) {
          if (!ref.mounted) return;
          if (state.phase != UpdatePhase.downloading) return;
          if (state.manifest?.versionCode != manifest.versionCode) return;
          state = UpdateStatus(
            phase: UpdatePhase.downloading,
            current: state.current,
            manifest: manifest,
            progress: progress,
            background: true,
          );
        },
      );
      if (!ref.mounted) return;
      if (state.manifest?.versionCode != manifest.versionCode) return;
      _readyPath = path;
      _readyCode = manifest.versionCode;
      state = UpdateStatus(
        phase: UpdatePhase.ready,
        current: state.current,
        manifest: manifest,
        progress: 1,
      );
    } on Exception {
      if (!ref.mounted) return;
      if (state.manifest?.versionCode != manifest.versionCode) return;
      // Quietly put the button back: the person can still tap Download and see
      // the real reason there.
      state = UpdateStatus(
        phase: UpdatePhase.available,
        current: state.current,
        manifest: manifest,
      );
    }
  }

  Future<void> install() async {
    if (state.isBusy) return;

    // A patch already downloaded only needs a cold restart.
    if (state.phase == UpdatePhase.restartRequired) {
      await restart();
      return;
    }

    // A Dart patch is downloaded into Shorebird's store and runs on the next
    // launch; it never opens Android's installer.
    if (state.patch) {
      final PatchUpdater? patches = _patches;
      if (patches != null) await _downloadPatch(patches);
      return;
    }

    final UpdateService? service = _service;
    final UpdateManifest? manifest = state.manifest;
    if (service == null || manifest == null) return;

    // Already fetched while the person was reading: go straight to Android.
    final String? ready = _readyPath;
    if (ready != null && _readyCode == manifest.versionCode) {
      state = UpdateStatus(
        phase: UpdatePhase.installing,
        current: state.current,
        manifest: manifest,
        progress: 1,
      );
      try {
        await _handOff(service, manifest, ready);
      } on PlatformException catch (failure) {
        // The cached file may have been cleared; let the next tap download it.
        _readyPath = null;
        _readyCode = null;
        _failed(
          failure.message ?? 'Android could not open the installer.',
          manifest,
        );
      } on MissingPluginException {
        _failed(
          'This build has no updater channel, so it cannot install.',
          manifest,
        );
      }
      return;
    }

    state = UpdateStatus(
      phase: UpdatePhase.downloading,
      current: state.current,
      manifest: manifest,
    );
    try {
      final String path = await service.download(
        manifest,
        onProgress: (double progress) {
          if (!ref.mounted) return;
          state = UpdateStatus(
            phase: UpdatePhase.downloading,
            current: state.current,
            manifest: manifest,
            progress: progress,
          );
        },
      );
      state = UpdateStatus(
        phase: UpdatePhase.installing,
        current: state.current,
        manifest: manifest,
        progress: 1,
      );
      await _handOff(service, manifest, path);
    } on UpdateFailure catch (failure) {
      _failed(failure.message, manifest);
    } on PlatformException catch (failure) {
      _failed(
        failure.message ?? 'Android could not open the installer.',
        manifest,
      );
    } on MissingPluginException {
      _failed(
        'This build has no updater channel, so it cannot install.',
        manifest,
      );
    }
  }

  /// Downloads the small patch and waits until Shorebird has staged it for the
  /// next launch. The automatic updater may already be fetching it, in which
  /// case update() returns early and the poll sees it land a moment later.
  Future<void> _downloadPatch(PatchUpdater patches) async {
    final InstalledVersion? current = state.current;
    state = UpdateStatus(
      phase: UpdatePhase.downloading,
      current: current,
      patch: true,
      message: 'Downloading the update...',
    );
    try {
      await patches.download();
    } on UpdateFailure catch (failure) {
      _failed(failure.message, null, patch: true);
      return;
    }
    if (!ref.mounted) return;

    PatchStatus next = await patches.check();
    final Duration wait = ref.read(patchPollIntervalProvider);
    for (int i = 0; i < 60 && next == PatchStatus.available; i++) {
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      if (!ref.mounted) return;
      next = await patches.check();
    }
    if (!ref.mounted) return;

    if (next == PatchStatus.restartRequired) {
      state = UpdateStatus(
        phase: UpdatePhase.restartRequired,
        current: current,
        patch: true,
        progress: 1,
      );
    } else if (next == PatchStatus.available) {
      state = UpdateStatus(
        phase: UpdatePhase.available,
        current: current,
        patch: true,
        message: 'The update is still downloading. Try again in a moment.',
      );
    } else {
      state = UpdateStatus(phase: UpdatePhase.upToDate, current: current);
    }
  }

  /// Closes the app cleanly so the next open runs the downloaded patch.
  Future<void> restart() async {
    if (state.phase != UpdatePhase.restartRequired) return;
    await ref.read(restartAppProvider)();
  }

  /// Opens Android's installer, or the one-time permission screen.
  Future<InstallOutcome> _handOff(
    UpdateService service,
    UpdateManifest manifest,
    String path,
  ) async {
    final InstallOutcome outcome = await service.install(path);
    if (!ref.mounted) return outcome;

    if (outcome == InstallOutcome.needsPermission) {
      _pendingPath = path;
      state = UpdateStatus(
        phase: UpdatePhase.installing,
        current: state.current,
        manifest: manifest,
        progress: 1,
        message:
            'Allow GStock to install updates, then come back. '
            'It continues by itself.',
      );
      return outcome;
    }

    _pendingPath = null;
    state = UpdateStatus(
      phase: UpdatePhase.installing,
      current: state.current,
      manifest: manifest,
      progress: 1,
      message: 'Finish the install in the system dialog.',
    );
    return outcome;
  }

  /// Called when the app returns to the foreground: the one-time grant is
  /// done, so the hand-off that was waiting finishes without another tap.
  Future<void> resumeInstall() async {
    final String? path = _pendingPath;
    final UpdateService? service = _service;
    final UpdateManifest? manifest = state.manifest;
    if (path == null || service == null || manifest == null) return;

    _pendingPath = null;
    try {
      final InstallOutcome outcome = await _handOff(service, manifest, path);
      if (!ref.mounted) return;
      if (outcome == InstallOutcome.needsPermission) {
        // Came back without granting: put the button back rather than bounce
        // the person into Settings again.
        _pendingPath = null;
        state = UpdateStatus(
          phase: UpdatePhase.available,
          current: state.current,
          manifest: manifest,
          message:
              'Installs are still blocked. Allow GStock in Settings, '
              'then tap again.',
        );
      }
    } on PlatformException catch (failure) {
      _failed(
        failure.message ?? 'Android could not open the installer.',
        manifest,
      );
    } on MissingPluginException {
      _failed(
        'This build has no updater channel, so it cannot install.',
        manifest,
      );
    }
  }

  void _failed(
    String? message,
    UpdateManifest? manifest, {
    bool patch = false,
  }) {
    if (!ref.mounted) return;
    state = UpdateStatus(
      phase: UpdatePhase.failed,
      current: state.current,
      manifest: manifest,
      message: message,
      patch: patch,
    );
  }
}
