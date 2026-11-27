import 'dart:async';

import '../models/scan_event.dart';

/// Single entry point for every barcode the app receives.
///
/// Screens subscribe to [scans] and stay unaware of the input device. Adding a
/// hardware scan-engine integration later only means adding a new emitter.
abstract interface class ScanService {
  Stream<ScanEvent> get scans;

  /// Called by the keyboard-wedge adapter for every completed gun scan.
  void reportGunScan(String raw);

  /// Called by the camera pipeline for every decoded barcode.
  void reportCameraScan(String raw);

  Future<void> dispose();
}

/// Default [ScanService]: normalises input, drops duplicates, broadcasts.
class ScanServiceController implements ScanService {
  ScanServiceController({
    this.dedupeWindow = const Duration(milliseconds: 350),
  });

  /// Scan guns frequently fire twice for one trigger pull. Identical values
  /// inside this window are treated as a single scan.
  final Duration dedupeWindow;

  final StreamController<ScanEvent> _controller =
      StreamController<ScanEvent>.broadcast();
  final Map<String, DateTime> _recent = <String, DateTime>{};

  @override
  Stream<ScanEvent> get scans => _controller.stream;

  @override
  void reportGunScan(String raw) => _emit(raw, ScanSource.gun);

  @override
  void reportCameraScan(String raw) => _emit(raw, ScanSource.camera);

  @override
  Future<void> dispose() async {
    _recent.clear();
    await _controller.close();
  }

  void _emit(String raw, ScanSource source) {
    final value = normaliseBarcode(raw);
    if (value.isEmpty || _controller.isClosed) {
      return;
    }

    final now = DateTime.now();
    final lastSeen = _recent[value];
    if (lastSeen != null && now.difference(lastSeen) < dedupeWindow) {
      return;
    }

    _recent[value] = now;
    if (_recent.length > 512) {
      _recent.removeWhere((key, seen) => now.difference(seen) > dedupeWindow);
    }

    _controller.add(ScanEvent(value: value, source: source, scannedAt: now));
  }
}

/// Strips the control characters scanners append (CR/LF/TAB) and trims.
String normaliseBarcode(String raw) =>
    raw.replaceAll(RegExp(r'[\r\n\t]'), '').trim();
