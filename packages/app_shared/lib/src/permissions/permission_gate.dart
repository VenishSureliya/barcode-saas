import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_permission.dart';
import 'permission_dialog.dart';
import 'permission_gateway.dart';
import 'permission_store.dart';

/// Asks for each permission this build declares that the device has not been
/// asked about yet.
///
/// On a fresh install that is the whole list, once. When a later build adds a
/// permission, its id is missing from the stored set, so the first launch of
/// that build asks for just that one. Nothing is asked on web or iOS: there is
/// no Android manifest to grant.
class PermissionGate extends ConsumerStatefulWidget {
  const PermissionGate({
    required this.child,
    this.permissions = AppPermission.required,
    super.key,
  });

  final Widget child;

  /// Overridable for tests; production uses [AppPermission.required].
  final List<AppPermission> permissions;

  @override
  ConsumerState<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends ConsumerState<PermissionGate> {
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _askPending());
  }

  Future<void> _askPending() async {
    if (_started || !mounted) return;
    _started = true;

    final PermissionGateway? gateway = ref.read(permissionGatewayProvider);
    if (gateway == null) return;

    final PermissionStore store = ref.read(permissionStoreProvider);
    final Set<String> asked;
    try {
      asked = await store.readAsked();
    } on MissingPluginException {
      // No storage on this shell; starting the app matters more than asking.
      return;
    } on PlatformException {
      return;
    }

    final List<AppPermission> pending = <AppPermission>[];
    for (final AppPermission permission in widget.permissions) {
      if (asked.contains(permission.id)) continue;
      final PermissionGrant grant;
      try {
        grant = await gateway.status(permission.id);
      } on MissingPluginException {
        continue;
      } on PlatformException {
        continue;
      }
      // Already allowed, or this native shell does not know the permission:
      // there is nothing to put on screen.
      if (grant == PermissionGrant.granted ||
          grant == PermissionGrant.unsupported) {
        continue;
      }
      pending.add(permission);
    }

    for (final AppPermission permission in pending) {
      if (!mounted) return;
      final bool allowed = await showPermissionDialog(context, permission);
      if (!mounted) return;
      // Remember before opening Settings: if Android kills the app while the
      // person is in the system screen, the same ask must not come back.
      try {
        await store.markAsked(permission.id);
      } on Exception {
        // Best effort: an unrecorded ask only means it is offered next launch.
      }
      if (!allowed) continue;
      try {
        await gateway.request(permission.id);
      } on MissingPluginException {
        // A native shell from before this channel existed.
      } on PlatformException {
        // This OEM's settings screen is unavailable; the update flow still
        // asks in context when an update is actually waiting.
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
