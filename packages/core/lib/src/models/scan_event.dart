/// Where a barcode value came from.
///
/// Both sources feed the same [ScanEvent] stream so no screen needs to know
/// whether a value arrived from a scan gun or the device camera.
enum ScanSource {
  /// USB or Bluetooth scanner in keyboard-wedge mode. Needs no permissions.
  gun,

  /// In-app camera scanning through a barcode/QR plugin.
  camera,
}

/// A single normalised barcode read.
class ScanEvent {
  const ScanEvent({
    required this.value,
    required this.source,
    required this.scannedAt,
  });

  final String value;
  final ScanSource source;
  final DateTime scannedAt;

  @override
  String toString() => 'ScanEvent($value, ${source.name})';
}
