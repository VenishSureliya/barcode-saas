import 'dart:convert';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeInstaller implements AppInstaller {
  _FakeInstaller({required this.directory});

  final String directory;
  final List<String> installs = <String>[];

  @override
  Future<InstalledVersion> current() async =>
      const InstalledVersion(name: '0.5.1', code: 29);

  @override
  Future<String> cacheDirectory() async => directory;

  @override
  Future<InstallOutcome> install(String apkPath) async {
    installs.add(apkPath);
    return InstallOutcome.launched;
  }
}

class _FakePatches implements PatchUpdater {
  _FakePatches(this.status);

  PatchStatus status;
  int checks = 0;
  int downloads = 0;
  bool fail = false;

  @override
  bool get isAvailable => true;

  @override
  Future<PatchStatus> check() async {
    checks++;
    return status;
  }

  @override
  Future<void> download() async {
    downloads++;
    if (fail) throw const UpdateFailure('The patch could not be downloaded.');
    if (status == PatchStatus.available) status = PatchStatus.restartRequired;
  }
}

void main() {
  final List<int> bytes = List<int>.generate(128, (int i) => i);

  Future<
    ({
      ProviderContainer container,
      UpdateController controller,
      _FakePatches patches,
      _FakeInstaller installer,
      List<int> restarts,
    })
  >
  controllerWith({
    PatchStatus patch = PatchStatus.available,
    int manifestCode = 29,
  }) async {
    final Directory cache = await Directory.systemTemp.createTemp('patch-test');
    addTearDown(() async {
      if (cache.existsSync()) await cache.delete(recursive: true);
    });
    final _FakeInstaller installer = _FakeInstaller(directory: cache.path);
    final _FakePatches patches = _FakePatches(patch);
    final UpdateService service = UpdateService(
      installer: installer,
      manifestUrl: 'https://example.com/latest.json',
      client: MockClient((http.Request _) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'versionName': '0.5.1',
            'versionCode': manifestCode,
            'apkUrl': 'https://example.com/stockly.apk',
            'sha256': sha256.convert(bytes).toString(),
          }),
          200,
        );
      }),
    );
    final List<int> restarts = <int>[];
    final ProviderContainer container = ProviderContainer(
      overrides: [
        updateServiceProvider.overrideWithValue(service),
        patchUpdaterProvider.overrideWithValue(patches),
        patchPollIntervalProvider.overrideWithValue(Duration.zero),
        restartAppProvider.overrideWithValue(() async => restarts.add(1)),
      ],
    );
    addTearDown(() {
      service.close();
      container.dispose();
    });
    final UpdateController controller = container.read(
      updateStatusProvider.notifier,
    );
    return (
      container: container,
      controller: controller,
      patches: patches,
      installer: installer,
      restarts: restarts,
    );
  }

  test('a waiting Dart patch is offered when no newer APK exists', () async {
    final result = await controllerWith();
    await result.controller.check();

    final UpdateStatus status = result.container.read(updateStatusProvider);
    expect(status.phase, UpdatePhase.available);
    expect(status.patch, isTrue);
    expect(status.manifest, isNull);
    expect(status.current?.label, '0.5.1+29');
    expect(result.patches.checks, 1);
    expect(result.installer.installs, isEmpty);
  });

  test(
    'downloading a patch stages it and asks for a restart, not a reinstall',
    () async {
      final result = await controllerWith();
      await result.controller.check();

      await result.controller.install();

      final UpdateStatus status = result.container.read(updateStatusProvider);
      expect(result.patches.downloads, 1);
      expect(status.phase, UpdatePhase.restartRequired);
      expect(status.patch, isTrue);
      expect(result.installer.installs, isEmpty);

      await result.controller.restart();
      expect(result.restarts, <int>[1]);
      expect(result.installer.installs, isEmpty);
    },
  );

  test(
    'an already downloaded patch reports restart required on launch',
    () async {
      final result = await controllerWith(patch: PatchStatus.restartRequired);
      await result.controller.check();

      final UpdateStatus status = result.container.read(updateStatusProvider);
      expect(status.phase, UpdatePhase.restartRequired);
      expect(status.patch, isTrue);
    },
  );

  test(
    'a newer APK wins over a patch because native code needs an install',
    () async {
      final result = await controllerWith(manifestCode: 30);
      await result.controller.check();

      final UpdateStatus status = result.container.read(updateStatusProvider);
      expect(status.phase, UpdatePhase.available);
      expect(status.patch, isFalse);
      expect(status.manifest?.versionCode, 30);
      expect(result.patches.checks, 0);
    },
  );

  test(
    'a failed patch download is reported without touching the installer',
    () async {
      final result = await controllerWith();
      await result.controller.check();
      result.patches.fail = true;

      await result.controller.install();

      final UpdateStatus status = result.container.read(updateStatusProvider);
      expect(status.phase, UpdatePhase.failed);
      expect(status.patch, isTrue);
      expect(status.message, contains('could not be downloaded'));
      expect(result.installer.installs, isEmpty);
    },
  );
}
