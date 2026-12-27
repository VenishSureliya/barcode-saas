import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Shows a one-off confetti burst over the whole app.
///
/// Call once after a paid cash sale is recorded. The overlay ignores pointers
/// and is hidden from assistive technology, so it never blocks the next tap or
/// announces decoration. The returned future completes when the burst has been
/// removed, or immediately under reduced motion where nothing plays.
///
/// [seed] makes the burst repeatable for tests; production calls can omit it.
Future<void> showSaleConfetti(BuildContext context, {int? seed}) {
  if (!context.mounted || Motion.reduced(context)) {
    return Future<void>.value();
  }
  final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return Future<void>.value();

  final int burstSeed =
      seed ?? (DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
  final Completer<void> completer = Completer<void>();
  OverlayEntry? entry;
  bool removed = false;

  void removeEntry() {
    if (removed) {
      if (!completer.isCompleted) completer.complete();
      return;
    }
    removed = true;
    final OverlayEntry? current = entry;
    entry = null;
    if (current != null) {
      current
        ..remove()
        ..dispose();
    }
    if (!completer.isCompleted) completer.complete();
  }

  final OverlayEntry newEntry = OverlayEntry(
    builder: (BuildContext context) =>
        _SaleConfettiOverlay(seed: burstSeed, onFinished: removeEntry),
  );
  entry = newEntry;
  overlay.insert(newEntry);
  return completer.future;
}

/// Constants and namespace entry point for the cash-sale celebration.
abstract final class SaleConfetti {
  /// How long one burst runs.
  ///
  /// A one-off celebration sits outside the three interaction timings in
  /// [Motion], which stay 100/180/260 ms for controls and transitions.
  static const Duration duration = Duration(milliseconds: 820);

  /// Number of pieces in one burst.
  static const int pieceCount = 32;

  /// Stable key on the overlay root, used by tests and integration checks.
  static const Key overlayKey = ValueKey<String>('sale-confetti');

  /// The only colours a piece may take: brand blue, its lighter ramp, and
  /// warm paper/ink neutrals. Red and amber stay reserved for problems and
  /// updates.
  static const List<Color> palette = <Color>[
    BrandColor.blue,
    Color(0xFF2F6BB0),
    Color(0xFF6E9FD6),
    Color(0xFFA9C7E8),
    Color(0xFFCBD9EA),
    BrandColor.paperRaised,
    BrandColor.paperEdge,
    BrandColor.paperInk,
  ];

  /// Namespaced alias for [showSaleConfetti].
  static Future<void> show(BuildContext context, {int? seed}) =>
      showSaleConfetti(context, seed: seed);
}

class _SaleConfettiOverlay extends StatefulWidget {
  const _SaleConfettiOverlay({required this.seed, required this.onFinished});

  final int seed;
  final VoidCallback onFinished;

  @override
  State<_SaleConfettiOverlay> createState() => _SaleConfettiOverlayState();
}

class _SaleConfettiOverlayState extends State<_SaleConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_ConfettiPiece> _pieces;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _pieces = _buildPieces(widget.seed);
    _controller = AnimationController(
      vsync: this,
      duration: SaleConfetti.duration,
    )..addStatusListener(_handleStatus);
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _controller.stop();
      _notifyFinished();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeStatusListener(_handleStatus)
      ..dispose();
    _notifyFinished();
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _notifyFinished();
  }

  void _notifyFinished() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      key: SaleConfetti.overlayKey,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _SaleConfettiPainter(
                progress: _controller,
                pieces: _pieces,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

enum _ConfettiShape { squircle, rectangle, ribbon }

class _ConfettiPiece {
  const _ConfettiPiece({
    required this.angle,
    required this.speed,
    required this.originJitter,
    required this.width,
    required this.height,
    required this.color,
    required this.shape,
    required this.rotation,
    required this.spin,
    required this.flipPhase,
    required this.flipSpeed,
  });

  final double angle;
  final double speed;
  final Offset originJitter;
  final double width;
  final double height;
  final Color color;
  final _ConfettiShape shape;
  final double rotation;
  final double spin;
  final double flipPhase;
  final double flipSpeed;
}

List<_ConfettiPiece> _buildPieces(int seed) {
  final math.Random random = math.Random(seed);
  final List<_ConfettiPiece> pieces = <_ConfettiPiece>[];

  for (int i = 0; i < SaleConfetti.pieceCount; i++) {
    final _ConfettiShape shape =
        _ConfettiShape.values[i % _ConfettiShape.values.length];
    final ({double width, double height}) size = _sizeFor(shape, random);

    pieces.add(
      _ConfettiPiece(
        // A popper's fan: mostly upward, with some sideways spread.
        angle: -math.pi / 2 + (random.nextDouble() - 0.5) * math.pi * 2.1,
        speed: 280 + random.nextDouble() * 400,
        originJitter: Offset(
          (random.nextDouble() - 0.5) * 32,
          (random.nextDouble() - 0.5) * 22,
        ),
        width: size.width,
        height: size.height,
        color: SaleConfetti.palette[i % SaleConfetti.palette.length],
        shape: shape,
        rotation: random.nextDouble() * math.pi * 2,
        spin: (random.nextDouble() - 0.5) * 18,
        flipPhase: random.nextDouble() * math.pi * 2,
        flipSpeed: 9 + random.nextDouble() * 9,
      ),
    );
  }
  return List<_ConfettiPiece>.unmodifiable(pieces);
}

({double width, double height}) _sizeFor(
  _ConfettiShape shape,
  math.Random random,
) {
  switch (shape) {
    case _ConfettiShape.squircle:
      final double side = 6 + random.nextDouble() * 4;
      return (width: side, height: side * (0.9 + random.nextDouble() * 0.2));
    case _ConfettiShape.rectangle:
      return (
        width: 5 + random.nextDouble() * 3,
        height: 9 + random.nextDouble() * 6,
      );
    case _ConfettiShape.ribbon:
      return (
        width: 3.5 + random.nextDouble() * 1.5,
        height: 13 + random.nextDouble() * 8,
      );
  }
}

class _SaleConfettiPainter extends CustomPainter {
  _SaleConfettiPainter({required this.progress, required this.pieces})
    : super(repaint: progress);

  final Animation<double> progress;
  final List<_ConfettiPiece> pieces;

  static const double _gravity = 1500;
  static const double _fadeInEnd = 0.08;
  static const double _fadeOutStart = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = progress.value;
    if (size.isEmpty || t <= 0 || t >= 1) return;

    final double elapsed =
        t *
        SaleConfetti.duration.inMicroseconds /
        Duration.microsecondsPerSecond;
    final double scale = (size.shortestSide / 700).clamp(0.55, 1.3);
    final Offset origin = Offset(size.width / 2, size.height * 0.36);
    final double alpha = _opacityAt(t);
    final Paint paint = Paint()..isAntiAlias = true;

    for (final _ConfettiPiece piece in pieces) {
      final Offset velocity =
          Offset(math.cos(piece.angle), math.sin(piece.angle)) *
          (piece.speed * scale);
      final Offset centre =
          origin +
          piece.originJitter * scale +
          velocity * elapsed +
          Offset(0, 0.5 * _gravity * scale * elapsed * elapsed);

      final double pop = t < _fadeInEnd ? 0.5 + 0.5 * (t / _fadeInEnd) : 1;
      final double flip = math
          .cos(piece.flipPhase + piece.flipSpeed * elapsed)
          .abs()
          .clamp(0.18, 1.0);
      final double width = piece.width * scale * pop;
      final double height = piece.height * scale * pop;
      final double corner = switch (piece.shape) {
        _ConfettiShape.squircle => math.min(width, height) * 0.42,
        _ConfettiShape.rectangle => math.min(width, height) * 0.18,
        _ConfettiShape.ribbon => width / 2,
      };
      final Rect rect = Rect.fromCenter(
        center: Offset.zero,
        width: width,
        height: height,
      );

      paint.color = piece.color.withValues(alpha: piece.color.a * alpha);
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate(piece.rotation + piece.spin * elapsed)
        ..scale(1, flip)
        ..drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(corner)),
          paint,
        )
        ..restore();
    }
  }

  double _opacityAt(double t) {
    if (t < _fadeInEnd) {
      return Curves.easeOut.transform(t / _fadeInEnd);
    }
    if (t > _fadeOutStart) {
      return 1 -
          Curves.easeIn.transform((t - _fadeOutStart) / (1 - _fadeOutStart));
    }
    return 1;
  }

  @override
  bool shouldRepaint(covariant _SaleConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.pieces != pieces;
}
