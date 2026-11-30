import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../providers/app_providers.dart';
import 'app_installer.dart';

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
  installing,
  failed,
}

class UpdateStatus {
  const UpdateStatus({
    required this.phase,
    this.current,
    this.manifest,
    this.progress = 0,
    this.message,
  });

  final UpdatePhase phase;
  final InstalledVersion? current;
  final UpdateManifest? manifest;
  final double progress;
  final String? message;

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

class UpdateController extends Notifier<UpdateStatus> {
  /// Set when Android sent the person to grant install permission. Coming back
  /// to the app retries automatically with the same file, so the grant is the
  /// only tap the person has to make.
  String? _pendingPath;

  @override
  UpdateStatus build() => UpdateStatus(
    phase: ref.watch(updateServiceProvider) == null
        ? UpdatePhase.unsupported
        : UpdatePhase.idle,
  );

  UpdateService? get _service => ref.read(updateServiceProvider);

  Future<void> check() async {
    final UpdateService? service = _service;
    if (service == null) {
      state = const UpdateStatus(phase: UpdatePhase.unsupported);
      return;
    }
    if (state.isBusy) return;

    state = UpdateStatus(phase: UpdatePhase.checking, current: state.current);
    try {
      final UpdateCheck result = await service.check();
      state = UpdateStatus(
        phase: result.latest == null
            ? UpdatePhase.upToDate
            : UpdatePhase.available,
        current: result.current,
        manifest: result.latest,
      );
    } on UpdateFailure catch (failure) {
      state = UpdateStatus(
        phase: UpdatePhase.failed,
        current: state.current,
        manifest: state.manifest,
        message: failure.message,
      );
    } on MissingPluginException {
      state = UpdateStatus(
        phase: UpdatePhase.failed,
        current: state.current,
        message: 'This build has no updater channel, so it cannot check.',
      );
    } on PlatformException catch (failure) {
      state = UpdateStatus(
        phase: UpdatePhase.failed,
        current: state.current,
        message: failure.message ?? 'Android could not read the version.',
      );
    }
  }

  Future<void> install() async {
    final UpdateService? service = _service;
    final UpdateManifest? manifest = state.manifest;
    if (service == null || manifest == null || state.isBusy) return;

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

  void _failed(String? message, UpdateManifest? manifest) {
    if (!ref.mounted) return;
    state = UpdateStatus(
      phase: UpdatePhase.failed,
      current: state.current,
      manifest: manifest,
      message: message,
    );
  }
}
