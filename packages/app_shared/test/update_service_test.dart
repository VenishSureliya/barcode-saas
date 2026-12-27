import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _BlockingPatches implements PatchUpdater {
  final Completer<void> started = Completer<void>();
  final Completer<void> release = Completer<void>();
  int checks = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<PatchStatus> check() async {
    checks++;
    return checks == 1 ? PatchStatus.available : PatchStatus.restartRequired;
  }

  @override
  Future<void> download() async {
    started.complete();
    await release.future;
  }
}

class _FakeInstaller implements AppInstaller {
  _FakeInstaller({this.directory = ''});

  final String directory;
  String? installed;

  @override
  Future<InstalledVersion> current() async =>
      InstalledVersion(name: '0.1.0', code: 2);

  @override
  Future<String> cacheDirectory() async => directory;

  @override
  Future<InstallOutcome> install(String apkPath) async {
    installed = apkPath;
    return InstallOutcome.launched;
  }
}

String _manifest({int code = 4, String? sha, List<int>? bytes}) {
  return jsonEncode(<String, dynamic>{
    'versionName': '0.1.0',
    'versionCode': code,
    'apkUrl': 'https://example.com/stockly.apk',
    'sha256': sha ?? sha256.convert(bytes ?? <int>[]).toString(),
  });
}

UpdateService _service(
  _FakeInstaller installer,
  Future<http.Response> Function(http.Request) handler,
) {
  return UpdateService(
    installer: installer,
    manifestUrl: 'https://example.com/latest.json',
    client: MockClient(handler),
  );
}

void main() {
  group('UpdateService.check', () {
    test('offers a newer version', () async {
      final UpdateService service = _service(
        _FakeInstaller(),
        (_) async => http.Response(_manifest(code: 4), 200),
      );
      addTearDown(service.close);

      final UpdateCheck check = await service.check();

      expect(check.current.label, '0.1.0+2');
      expect(check.latest?.versionCode, 4);
    });

    test('ignores a manifest that is not newer', () async {
      final UpdateService service = _service(
        _FakeInstaller(),
        (_) async => http.Response(_manifest(code: 2), 200),
      );
      addTearDown(service.close);

      expect((await service.check()).latest, isNull);
    });

    test('treats 404 as nothing published yet', () async {
      final UpdateService service = _service(
        _FakeInstaller(),
        (_) async => http.Response('not found', 404),
      );
      addTearDown(service.close);

      final UpdateCheck check = await service.check();

      expect(check.latest, isNull);
      expect(check.current.code, 2);
    });

    test('reports a broken manifest as a readable failure', () async {
      final UpdateService service = _service(
        _FakeInstaller(),
        (_) async => http.Response('<html>', 200),
      );
      addTearDown(service.close);

      expect(service.check(), throwsA(isA<UpdateFailure>()));
    });

    test('reports an unreachable server as a readable failure', () async {
      final UpdateService service = _service(
        _FakeInstaller(),
        (_) async => throw const SocketException('offline'),
      );
      addTearDown(service.close);

      expect(service.check(), throwsA(isA<UpdateFailure>()));
    });
  });

  test('a patch download status uses a typographic ellipsis', () async {
    final _BlockingPatches patches = _BlockingPatches();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        updateServiceProvider.overrideWithValue(null),
        patchUpdaterProvider.overrideWithValue(patches),
        patchPollIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
    final UpdateController controller = container.read(
      updateStatusProvider.notifier,
    );
    await controller.check();
    expect(container.read(updateStatusProvider).phase, UpdatePhase.available);

    final Future<void> install = controller.install();
    await patches.started.future;

    final UpdateStatus status = container.read(updateStatusProvider);
    expect(status.phase, UpdatePhase.downloading);
    expect(status.message, 'Downloading the update…');
    expect(status.message, isNot(contains('...')));

    patches.release.complete();
    await install;
    expect(
      container.read(updateStatusProvider).phase,
      UpdatePhase.restartRequired,
    );
  });

  group('UpdateService.download', () {
    late Directory cache;

    setUp(() async {
      cache = await Directory.systemTemp.createTemp('update-test');
    });
    tearDown(() async {
      if (cache.existsSync()) await cache.delete(recursive: true);
    });

    test('writes the APK when the fingerprint matches', () async {
      final List<int> bytes = List<int>.generate(2048, (int i) => i % 251);
      final UpdateService service = _service(
        _FakeInstaller(directory: cache.path),
        (_) async => http.Response.bytes(bytes, 200),
      );
      addTearDown(service.close);

      final String path = await service.download(
        UpdateManifest.fromJson(
          jsonDecode(_manifest(bytes: bytes)) as Map<String, dynamic>,
        ),
      );

      expect(File(path).readAsBytesSync(), bytes);
    });

    test('deletes a download that does not match its fingerprint', () async {
      final UpdateService service = _service(
        _FakeInstaller(directory: cache.path),
        (_) async => http.Response.bytes(<int>[1, 2, 3], 200),
      );
      addTearDown(service.close);

      final UpdateManifest manifest = UpdateManifest.fromJson(
        jsonDecode(_manifest(sha: 'b' * 64)) as Map<String, dynamic>,
      );

      await expectLater(
        service.download(manifest),
        throwsA(isA<UpdateFailure>()),
      );
      expect(cache.listSync(), isEmpty);
    });
  });
}
