import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What Android says about a permission right now.
enum PermissionGrant { granted, denied, unsupported }

/// The platform half of the startup permission ask.
///
/// Faked in tests, so the gate never needs a device. A settings-backed
/// permission cannot be granted from inside the app, so [request] only opens
/// the system screen; the next [status] read is the authoritative answer.
abstract interface class PermissionGateway {
  Future<PermissionGrant> status(String id);

  Future<void> request(String id);
}

/// Talks to `MainActivity` over a method channel, next to the updater. No
/// plugin: there is one permission, and the check lives where Settings does.
class AndroidPermissionGateway implements PermissionGateway {
  const AndroidPermissionGateway();

  static const MethodChannel _channel = MethodChannel('app/permissions');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<PermissionGrant> status(String id) async {
    final String? value = await _channel.invokeMethod<String>(
      'status',
      <String, String>{'id': id},
    );
    return switch (value) {
      'granted' => PermissionGrant.granted,
      'denied' => PermissionGrant.denied,
      _ => PermissionGrant.unsupported,
    };
  }

  @override
  Future<void> request(String id) async {
    await _channel.invokeMethod<void>('request', <String, String>{'id': id});
  }
}

/// Null where there is no manifest to ask about (web, iOS): the gate then does
/// nothing and the app starts exactly as before.
final Provider<PermissionGateway?> permissionGatewayProvider =
    Provider<PermissionGateway?>(
      (Ref ref) => AndroidPermissionGateway.isSupported
          ? const AndroidPermissionGateway()
          : null,
    );
