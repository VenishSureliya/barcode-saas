import 'dart:convert';
import 'dart:io';

import 'package:app_shared/app_shared.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Returns the outcomes it was given, in order, and records every hand-off.
class _ScriptedInstaller implements AppInstaller {
  _ScriptedInstaller({
    required this.directory,
    required List<InstallOutcome> outcomes,
  }) : _outcomes = List<InstallOutcome>.of(outcomes);

  final String directory;
  final List<InstallOutcome> _outcomes;
  final List<String> calls = <String>[];

  @override
  Future<InstalledVersion> current() async =>
      const InstalledVersion(name: '0.1.0', code: 7);

  @override
  Future<String> cacheDirectory() async => directory;

  @override
  Future<InstallOutcome> install(String apkPath) async {
    calls.add(apkPath);
    return _outcomes.removeAt(0);
  }
}

void main() {
  final List<int> bytes = List<int>.generate(512, (int i) => i % 251);

  late Directory cache;
  int apkRequests = 0;
  bool failApk = false;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('install-test');
    apkRequests = 0;
    failApk = false;
  });
  tearDown(() async {
    if (cache.existsSync()) await cache.delete(recursive: true);
  });

  MockClient client() => MockClient((http.Request request) async {
    if (request.url.path.endsWith('latest.json')) {
      return http.Response(
        jsonEncode(<String, dynamic>{
          'versionName': '0.1.0',
          'versionCode': 8,
          'apkUrl': 'https://example.com/gstock.apk',
          'sha256': sha256.convert(bytes).toString(),
        }),
        200,
      );
    }
    apkRequests++;
    if (failApk) return http.Response('no', 500);
    return http.Response.bytes(bytes, 200);
  });

  Future<(ProviderContainer, UpdateController, _ScriptedInstaller)>
  controllerWith(List<InstallOutcome> outcomes, {bool onWifi = false}) async {
    final _ScriptedInstaller installer = _ScriptedInstaller(
      directory: cache.path,
      outcomes: outcomes,
    );
    final UpdateService service = UpdateService(
      installer: installer,
      manifestUrl: 'https://example.com/latest.json',
      client: client(),
    );
    final ProviderContainer container = ProviderContainer(
      overrides: [
        updateServiceProvider.overrideWithValue(service),
        onWifiProvider.overrideWithValue(() async => onWifi),
      ],
    );
    addTearDown(() {
      service.close();
      container.dispose();
    });
    final UpdateController controller = container.read(
      updateStatusProvider.notifier,
    );
    await controller.check();
    return (container, controller, installer);
  }

  Future<void> waitUntil(bool Function() done, String what) async {
    for (int i = 0; i < 500; i++) {
      if (done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('timed out waiting for $what');
  }

  test('a blocked install asks for the grant and finishes on return', () async {
    final (
      ProviderContainer container,
      UpdateController controller,
      _ScriptedInstaller installer,
    ) = await controllerWith(<InstallOutcome>[
      InstallOutcome.needsPermission,
      InstallOutcome.launched,
    ]);
    expect(container.read(updateStatusProvider).phase, UpdatePhase.available);

    await controller.install();

    UpdateStatus status = container.read(updateStatusProvider);
    expect(status.phase, UpdatePhase.installing);
    expect(status.message, contains('Allow GStock'));

    await controller.resumeInstall();

    status = container.read(updateStatusProvider);
    expect(status.message, contains('system dialog'));
    expect(installer.calls.length, 2);
  });

  test('coming back without the grant offers the button again', () async {
    final (
      ProviderContainer container,
      UpdateController controller,
      _ScriptedInstaller installer,
    ) = await controllerWith(<InstallOutcome>[
      InstallOutcome.needsPermission,
      InstallOutcome.needsPermission,
    ]);

    await controller.install();
    await controller.resumeInstall();

    final UpdateStatus status = container.read(updateStatusProvider);
    expect(status.phase, UpdatePhase.available);
    expect(status.message, contains('still blocked'));
    expect(installer.calls.length, 2);
  });

  test('resuming with nothing waiting is a no-op', () async {
    final (
      ProviderContainer container,
      UpdateController controller,
      _ScriptedInstaller installer,
    ) = await controllerWith(<InstallOutcome>[
      InstallOutcome.launched,
    ]);

    await controller.resumeInstall();

    expect(container.read(updateStatusProvider).phase, UpdatePhase.available);
    expect(installer.calls, isEmpty);
  });

  test(
    'on Wi-Fi it fetches ahead, so Install needs no second download',
    () async {
      final (
        ProviderContainer container,
        UpdateController controller,
        _ScriptedInstaller installer,
      ) = await controllerWith(<InstallOutcome>[
        InstallOutcome.launched,
      ], onWifi: true);

      await waitUntil(
        () => container.read(updateStatusProvider).phase == UpdatePhase.ready,
        'the pre-download',
      );
      final UpdateStatus ready = container.read(updateStatusProvider);
      expect(ready.background, isFalse);
      expect(apkRequests, 1);

      await controller.install();

      expect(apkRequests, 1, reason: 'the ready file must be reused');
      expect(installer.calls, hasLength(1));
      expect(
        container.read(updateStatusProvider).message,
        contains('system dialog'),
      );
    },
  );

  test('on mobile data it waits for the tap', () async {
    final (
      ProviderContainer container,
      UpdateController controller,
      _ScriptedInstaller installer,
    ) = await controllerWith(<InstallOutcome>[
      InstallOutcome.launched,
    ]);

    expect(container.read(updateStatusProvider).phase, UpdatePhase.available);
    expect(apkRequests, 0);

    await controller.install();

    expect(apkRequests, 1);
    expect(installer.calls, hasLength(1));
  });

  test('a failed pre-download puts the download button back', () async {
    failApk = true;
    final (
      ProviderContainer container,
      UpdateController controller,
      _ScriptedInstaller installer,
    ) = await controllerWith(<InstallOutcome>[
      InstallOutcome.launched,
    ], onWifi: true);

    await waitUntil(
      () =>
          apkRequests == 1 &&
          container.read(updateStatusProvider).phase == UpdatePhase.available,
      'the failed pre-download',
    );
    expect(apkRequests, 1);

    failApk = false;
    await controller.install();

    expect(apkRequests, 2);
    expect(installer.calls, hasLength(1));
  });
}
