import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the installed app calls itself. `code` is the Android `versionCode`,
/// the only number the update decision uses.
@immutable
class InstalledVersion {
  const InstalledVersion({required this.name, required this.code});

  final String name;
  final int code;

  String get label => code == 0 ? name : '$name+$code';
}

/// What happened when Android was asked to install.
///
/// A sideloaded app may need a one-time "allow installs from this app" grant
/// before the system installer will open. That is a policy boundary, not a
/// bug: [needsPermission] means the settings screen is now on top and the same
/// call will work once the person comes back.
enum InstallOutcome { launched, needsPermission }

/// The platform half of the updater: what is installed, where to put a
/// download, and how to hand an APK to Android.
///
/// Faked in tests, so the update logic never needs a device.
abstract interface class AppInstaller {
  Future<InstalledVersion> current();

  Future<String> cacheDirectory();

  Future<InstallOutcome> install(String apkPath);
}

/// Talks to `MainActivity` over a method channel - no plugin, no extra
/// dependency, and the signature check stays on the side that can do it.
class AndroidInstaller implements AppInstaller {
  const AndroidInstaller();

  static const MethodChannel _channel = MethodChannel('app/updater');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<InstalledVersion> current() async {
    final Map<Object?, Object?>? info = await _channel
        .invokeMapMethod<Object?, Object?>('version');
    return InstalledVersion(
      name: info?['name'] as String? ?? '',
      code: (info?['code'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<String> cacheDirectory() async =>
      await _channel.invokeMethod<String>('cacheDir') ?? '';

  @override
  Future<InstallOutcome> install(String apkPath) async {
    final String? outcome = await _channel.invokeMethod<String>(
      'install',
      <String, String>{'path': apkPath},
    );
    return outcome == 'permission'
        ? InstallOutcome.needsPermission
        : InstallOutcome.launched;
  }
}
