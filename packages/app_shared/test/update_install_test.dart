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

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('install-test');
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
    return http.Response.bytes(bytes, 200);
  });

  Future<(ProviderContainer, UpdateController, _ScriptedInstaller)>
  controllerWith(List<InstallOutcome> outcomes) async {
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
      overrides: [updateServiceProvider.overrideWithValue(service)],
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
}
