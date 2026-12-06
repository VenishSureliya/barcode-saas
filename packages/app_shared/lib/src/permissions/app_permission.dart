import 'package:flutter/foundation.dart';

/// A permission the app asks for while running, with the reason the person
/// hears before Android's own screen appears.
@immutable
class AppPermission {
  const AppPermission({
    required this.id,
    required this.title,
    required this.reason,
  });

  /// The name the Android side knows, e.g. `installUpdates`.
  final String id;

  /// One line naming what is being allowed.
  final String title;

  /// Why, in the person's terms, and how to undo it.
  final String reason;

  /// Without it, every update detours through Android's settings screen
  /// instead of installing at once.
  static const AppPermission installUpdates = AppPermission(
    id: 'installUpdates',
    title: 'Allow GStock to install its updates',
    reason:
        'GStock downloads updates itself. Android asks you to allow this app '
        'once; after that every update is one tap. You can turn it off again '
        'in Android settings.',
  );

  /// Used only when the person taps "Scan barcode" while linking a product.
  /// The camera is never opened in the background.
  static const AppPermission camera = AppPermission(
    id: 'camera',
    title: 'Allow GStock to use the camera',
    reason:
        'The camera reads a product barcode when you tap Scan. GStock does not '
        'take photos or use the camera at any other time. You can turn it off '
        'again in Android settings.',
  );

  /// Everything this build needs. A new entry here is asked for on the first
  /// launch of the build that adds it, and never again on that device.
  static const List<AppPermission> required = <AppPermission>[
    installUpdates,
    camera,
  ];
}
