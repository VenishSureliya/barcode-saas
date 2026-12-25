import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// A camera that reports what it was asked to do, so the order of start, stop
/// and dispose can be checked without a phone camera.
class FakeScannerPlatform extends MobileScannerPlatform {
  final StreamController<BarcodeCapture?> _barcodes =
      StreamController<BarcodeCapture?>.broadcast();
  final List<String> events = <String>[];
  Completer<void>? startGate;

  @override
  Stream<BarcodeCapture?> get barcodesStream => _barcodes.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream<TorchState>.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream<double>.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    events.add('start');
    final Completer<void>? gate = startGate;
    if (gate != null) await gate.future;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
      numberOfCameras: 1,
    );
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }

  @override
  Future<void> dispose() async {
    events.add('dispose');
  }

  @override
  Future<void> updateScanWindow(Rect? window) async {}

  @override
  Widget buildCameraView() => const SizedBox.expand();

  void emit(String value) {
    _barcodes.add(
      BarcodeCapture(
        barcodes: <Barcode>[
          Barcode(rawValue: value, format: BarcodeFormat.ean13),
        ],
      ),
    );
  }
}

FakeScannerPlatform installFakeScannerPlatform() {
  final MobileScannerPlatform original = MobileScannerPlatform.instance;
  final FakeScannerPlatform fake = FakeScannerPlatform();
  MobileScannerPlatform.instance = fake;
  MobileScannerController.resetPlatformSessionOwner();
  addTearDown(() {
    MobileScannerPlatform.instance = original;
    MobileScannerController.resetPlatformSessionOwner();
  });
  return fake;
}
