import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_page_route.dart';
import '../ui/app_pressable.dart';
import '../ui/button_label.dart';

/// Opens the camera as a full page and resolves with the first barcode read.
///
/// A dialog was the wrong shape for this: the camera is the whole point, and a
/// 260 px window inside a modal makes a package label hard to line up. The page
/// gives the preview the room it needs, and closing it returns to the field, so
/// typing stays one tap away.
Future<String?> showBarcodeScanner(BuildContext context) async {
  final PageRoute<String> route = appPageRoute<String>(
    const BarcodeScannerPage(),
  );
  final String? value = await Navigator.of(context).push<String>(route);
  // The push future completes as soon as the route is popped, before its exit
  // transition finishes. Wait for the transition to finish so the scanner
  // page is gone before the code is handed to the cart.
  await route.completed;
  return value;
}

/// The camera, the frame and the way back to the keyboard.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    // This page starts and stops the camera itself, in that order. Letting the
    // widget auto-start races the widget's own disposal against the controller
    // dispose and can leave the native camera/ML Kit session alive behind the
    // next page, making the whole app lag until the process restarts.
    autoStart: false,
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const <BarcodeFormat>[
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.codabar,
      BarcodeFormat.itf14,
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.qrCode,
    ],
  );
  bool _handled = false;
  bool _leaving = false;
  bool _disposed = false;
  Future<void>? _stopFuture;

  @override
  void initState() {
    super.initState();
    // MobileScanner attaches the controller during the first build; start once
    // the widget exists so start() never waits on an unattached controller.
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (_leaving || _disposed) return;
    unawaited(_startCamera());
  }

  Future<void> _startCamera() async {
    try {
      await _controller.start();
    } on Object {
      // The camera error is shown in the preview's errorBuilder; the typed
      // barcode path stays available.
    }
  }

  /// Stops the camera once. It does not wait on a start that is still in
  /// flight: closing the page must stay immediate, and disposing the
  /// controller releases a pending start session. The shared future makes a
  /// dispose arriving while the stop is running wait for it instead of
  /// disposing the controller underneath it.
  Future<void> _stopCamera() => _stopFuture ??= _stopCameraOnce();

  Future<void> _stopCameraOnce() async {
    try {
      await _controller.stop();
    } on Object {
      // Nothing to stop when the camera never started.
    }
  }

  Future<void> _finish(String? value) async {
    if (_leaving) return;
    _leaving = true;
    await _stopCamera();
    if (!mounted) return;
    Navigator.of(context).pop(value);
  }

  @override
  void dispose() {
    _disposed = true;
    _leaving = true;
    unawaited(_disposeCamera());
    super.dispose();
  }

  Future<void> _disposeCamera() async {
    await _stopCamera();
    try {
      // A start that settled while the route was animating out may have left
      // the camera running after the stop above was a no-op.
      await _controller.stop();
    } on Object {
      // Already stopped, or the controller is disposed.
    }
    try {
      await _controller.dispose();
    } on Object {
      // The page is gone; there is no one left to show a disposal failure to.
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || _leaving) return;
    for (final Barcode barcode in capture.barcodes) {
      final String? raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) continue;
      _handled = true;
      unawaited(HapticFeedback.mediumImpact());
      unawaited(_finish(raw));
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_finish(null));
      },
      child: ColoredBox(
        color: theme.colorScheme.background,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              // The video takes the room it can get, but the page never assumes
              // that room exists: at 200 % text on a 320 px phone the header and
              // the action alone are taller than the screen, so the column
              // scrolls instead of clipping the preview to nothing.
              final double available = constraints.maxHeight - Space.lg * 2;
              final double previewHeight = math.max(
                200,
                math.min(available * .58, 520),
              );

              return SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 560,
                      minHeight: math.max(0, available),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _header(context),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Space.lg,
                          ),
                          child: _CameraWell(
                            controller: _controller,
                            onDetect: _onDetect,
                            previewHeight: previewHeight,
                          ),
                        ),
                        ShadButton.outline(
                          height: AppTheme.controlHeight,
                          onPressed: () => unawaited(_finish(null)),
                          child: const ButtonLabel('Type it instead'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            _RoundButton(
              icon: LucideIcons.x,
              label: 'Close the scanner',
              onTap: () => unawaited(_finish(null)),
            ),
            const Spacer(),
            ValueListenableBuilder<MobileScannerState>(
              valueListenable: _controller,
              builder:
                  (
                    BuildContext context,
                    MobileScannerState state,
                    Widget? child,
                  ) {
                    // A front camera and a camera without a light both leave
                    // this slot empty, so the header does not shift when the
                    // answer arrives.
                    if (state.torchState == TorchState.unavailable) {
                      return const SizedBox.square(dimension: 48);
                    }
                    final bool on = state.torchState == TorchState.on;
                    return _RoundButton(
                      icon: on
                          ? LucideIcons.flashlightOff
                          : LucideIcons.flashlight,
                      label: on ? 'Turn the torch off' : 'Turn the torch on',
                      onTap: state.isInitialized
                          ? () => unawaited(_controller.toggleTorch())
                          : null,
                    );
                  },
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Text(
          'Scan a barcode',
          textAlign: TextAlign.center,
          style: theme.textTheme.h3.copyWith(
            color: theme.fg,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: Space.sm),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              'Point the camera at the barcode on the package. It fills the '
              'field for you, and you can still type it instead.',
              textAlign: TextAlign.center,
              style: theme.muted,
            ),
          ),
        ),
      ],
    );
  }
}

/// The preview with a measured window cut into it, and the guidance under it.
///
/// The frame is drawn, not an image: a tinted window, four white corners and a
/// dimmed surround. That is enough guidance without covering the label the
/// camera is trying to read. The caption is a real row below the preview, not
/// text laid over the video, so at 200 % it takes the height it needs instead
/// of colliding with the frame.
class _CameraWell extends StatelessWidget {
  const _CameraWell({
    required this.controller,
    required this.onDetect,
    required this.previewHeight,
  });

  final MobileScannerController controller;
  final ValueChanged<BarcodeCapture> onDetect;

  /// The room the video itself gets. The caption comes on top of this.
  final double previewHeight;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    const Color white = Color(0xFFFFFFFF);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.dialogCorner),
      child: ColoredBox(
        // The page background is ink in dark mode, so the panel lifts to the
        // wash there; in light mode ink is the panel itself.
        color: theme.brightness == Brightness.dark
            ? theme.wash
            : BrandColor.ink,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: previewHeight,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final Rect window = _windowFor(constraints.biggest);

                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      MobileScanner(
                        controller: controller,
                        onDetect: onDetect,
                        errorBuilder:
                            (
                              BuildContext context,
                              MobileScannerException error,
                            ) {
                              return _CameraUnavailable(theme: theme);
                            },
                      ),
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _FramePainter(
                            window: window,
                            dim: const Color(0x800B1118),
                            tint: BrandColor.blueOnDark.withValues(alpha: .16),
                            bracket: white,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.xl,
                Space.md,
                Space.xl,
                Space.lg,
              ),
              child: Column(
                children: <Widget>[
                  Text(
                    'Hold the barcode inside the frame',
                    textAlign: TextAlign.center,
                    style: theme.bodyStrong.copyWith(color: white),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'It fills the field the moment it reads.',
                    textAlign: TextAlign.center,
                    style: theme.tiny.copyWith(
                      color: white.withValues(alpha: .78),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A wide window, because a barcode is a line rather than a square, but
  /// never taller than the preview it sits in.
  Rect _windowFor(Size size) {
    final double width = math.min(size.width * .72, 360);
    final double height = math.min(width * .58, size.height * .72);
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: width,
      height: height,
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable({required this.theme});

  final ShadThemeData theme;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: theme.wash,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                LucideIcons.cameraOff,
                size: 28,
                color: theme.colorScheme.mutedForeground,
              ),
              const SizedBox(height: Space.md),
              Text(
                'The camera could not start on this device. Type the barcode '
                'instead.',
                textAlign: TextAlign.center,
                style: theme.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.window,
    required this.dim,
    required this.tint,
    required this.bracket,
  });

  final Rect window;
  final Color dim;
  final Color tint;
  final Color bracket;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect outer = RRect.fromRectAndCorners(Offset.zero & size);
    final RRect cut = RRect.fromRectAndRadius(
      window,
      const Radius.circular(16),
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRRect(outer),
        Path()..addRRect(cut),
      ),
      Paint()..color = dim,
    );
    canvas.drawRRect(cut, Paint()..color = tint);

    final Paint stroke = Paint()
      ..color = bracket
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const double arm = 24;
    final double left = window.left;
    final double top = window.top;
    final double right = window.right;
    final double bottom = window.bottom;

    final Path corners = Path()
      // Top left, then round the rectangle clockwise.
      ..moveTo(left, top + arm)
      ..lineTo(left, top)
      ..lineTo(left + arm, top)
      ..moveTo(right - arm, top)
      ..lineTo(right, top)
      ..lineTo(right, top + arm)
      ..moveTo(right, bottom - arm)
      ..lineTo(right, bottom)
      ..lineTo(right - arm, bottom)
      ..moveTo(left + arm, bottom)
      ..lineTo(left, bottom)
      ..lineTo(left, bottom - arm);
    canvas.drawPath(corners, stroke);
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.window != window ||
      old.dim != dim ||
      old.tint != tint ||
      old.bracket != bracket;
}

/// A circular control that keeps its 48 px target on any surface.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPressable(
      onTap: onTap ?? () {},
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          width: 48,
          height: 48,
          decoration: AppTheme.surface(
            color: state.hovered
                ? theme.colorScheme.accent
                : theme.colorScheme.card,
            borderColor: state.focused
                ? theme.colorScheme.ring
                : theme.colorScheme.border,
            borderWidth: state.focused ? 2 : 1,
            radius: BorderRadius.circular(999),
          ),
          child: Icon(icon, size: 20, color: theme.fg),
        );
      },
    );
  }
}
