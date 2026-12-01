import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Pull to refresh with the page itself under the finger.
///
/// The stock refresh spinner hovers over the content. Here the whole page moves
/// down with the drag, which opens a gap above it; the mark and the instruction
/// live in that gap, uncovered as it grows. On release the page either closes
/// again (the pull was short) or stays open while [onRefresh] runs, then closes
/// once the new rows are in.
///
/// Only the native app uses this; the web build keeps its ordinary scroll
/// behaviour because a mouse drag down a page is not a refresh.
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({
    required this.onRefresh,
    required this.child,
    super.key,
  });

  /// Runs while the page is held open. Completing it closes the gap.
  final Future<void> Function() onRefresh;

  final Widget child;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh>
    with TickerProviderStateMixin {
  /// How far the finger must go before letting go refreshes.
  static const double _threshold = 64;

  /// How far the page stays down while the new rows load. Enough for the mark
  /// and its caption.
  static const double _hold = 64;

  /// A hard stop, so a long drag cannot push the page off the window.
  static const double _maxPull = 168;

  double _offset = 0;
  bool _dragging = false;
  bool _refreshing = false;
  bool _reduced = false;

  /// Drives the page back up, or down to its held position.
  late final AnimationController _settle;

  /// Runs the scanner across the mark while a refresh is in flight.
  late final AnimationController _sweep;

  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this)
      ..addListener(_onSettleTick)
      ..addStatusListener(_onSettleStatus);
    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = Motion.reduced(context);
  }

  @override
  void dispose() {
    _settle.dispose();
    _sweep.dispose();
    super.dispose();
  }

  void _onSettleTick() {
    final double t = Curves.easeOutCubic.transform(_settle.value);
    setState(() => _offset = _from + (_to - _from) * t);
  }

  void _onSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _refreshing && _to == 0) {
      setState(() => _refreshing = false);
    }
  }

  void _animateOffset(double target, Duration duration) {
    _settle.stop();
    _from = _offset;
    _to = target;

    final Duration length = Motion.of(context, duration);
    if (length == Duration.zero) {
      setState(() {
        _offset = target;
        if (target == 0) _refreshing = false;
      });
      return;
    }

    _settle.duration = length;
    _settle.forward(from: 0);
  }

  void _pullBy(double delta) {
    final double next = (_offset + delta).clamp(0.0, _maxPull).toDouble();
    if (next == _offset) return;
    setState(() => _offset = next);
  }

  /// The finger went back up past where the pull started and the page began to
  /// scroll. Drop the pull instead of refreshing on release.
  void _abandon() {
    _dragging = false;
    _animateOffset(0, Motion.fast);
  }

  void _release() {
    if (_refreshing) return;

    if (_offset >= _threshold) {
      setState(() => _refreshing = true);
      if (!_reduced) _sweep.repeat();
      _animateOffset(_hold, Motion.base);
      unawaited(_refresh());
      return;
    }

    _animateOffset(0, Motion.base);
  }

  Future<void> _refresh() async {
    try {
      await widget.onRefresh();
    } on Object {
      // The page renders its own failure; the gap still has to close.
    }
    if (!mounted) return;
    _sweep.stop();
    _animateOffset(0, Motion.slow);
  }

  bool _onScroll(ScrollNotification notification) {
    // Only this page's own scroll view drives the gesture; a horizontally
    // scrolling table inside it must not.
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null && !_refreshing) {
        _dragging = true;
      }
      return false;
    }

    if (notification is ScrollUpdateNotification && _dragging && !_refreshing) {
      if (notification.dragDetails != null &&
          _offset > 0 &&
          notification.metrics.pixels > notification.metrics.minScrollExtent) {
        _abandon();
      }
      return false;
    }

    if (notification is OverscrollNotification && _dragging && !_refreshing) {
      if (notification.dragDetails != null &&
          notification.metrics.extentBefore <= 0 &&
          notification.overscroll < 0) {
        _pullBy(-notification.overscroll);
      }
      return false;
    }

    if (notification is ScrollEndNotification && _dragging && !_refreshing) {
      _dragging = false;
      _release();
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final double progress = (_offset / _threshold).clamp(0.0, 1.0).toDouble();
    final bool showMark = _offset > 0.5 || _refreshing;

    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(0, _offset),
              child: widget.child,
            ),
          ),
          if (showMark)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _offset,
              // The mark is attached to the page: as the gap opens it rises out
              // from under the content, and it sinks back as the gap closes.
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.bottomCenter,
                  minHeight: 0,
                  maxHeight: _hold,
                  child: Opacity(
                    // Fade in over the last third of the pull so a tiny motion
                    // does not flash a clipped mark.
                    opacity: (_offset / 48).clamp(0.0, 1.0).toDouble(),
                    child: _Mark(
                      progress: progress,
                      refreshing: _refreshing,
                      sweep: _sweep,
                      reduced: _reduced,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The mark and its instruction, drawn into the gap above the page.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.progress,
    required this.refreshing,
    required this.sweep,
    required this.reduced,
  });

  /// 0 at rest, 1 at the release threshold.
  final double progress;
  final bool refreshing;
  final Animation<double> sweep;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String label = refreshing
        ? 'Refreshing…'
        : progress >= 1
        ? 'Release to refresh'
        : 'Pull to refresh';

    return Semantics(
      container: true,
      liveRegion: refreshing,
      label: label,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AnimatedBuilder(
              animation: sweep,
              builder: (BuildContext context, Widget? child) {
                final double line = refreshing
                    ? (reduced ? 0.62 : _pingPong(sweep.value))
                    : progress;
                return CustomPaint(
                  size: const Size(56, 24),
                  painter: _ScanPainter(
                    line: line,
                    accent: theme.colorScheme.primary,
                    track: theme.colorScheme.border,
                  ),
                );
              },
            ),
            const SizedBox(height: Space.xs + 2),
            Text(label, style: theme.tiny),
          ],
        ),
      ),
    );
  }

  static double _pingPong(double t) => t <= 0.5 ? t * 2 : 2 - t * 2;
}

/// A miniature barcode with a scanner crossing it.
///
/// The bars light up as the line passes, so the mark reads as work in progress
/// rather than decoration. While pulling the line is the finger's progress;
/// while refreshing it sweeps back and forth.
class _ScanPainter extends CustomPainter {
  const _ScanPainter({
    required this.line,
    required this.accent,
    required this.track,
  });

  final double line;
  final Color accent;
  final Color track;

  static const List<double> _bars = <double>[
    0.42,
    0.7,
    0.3,
    0.9,
    0.55,
    1,
    0.5,
    0.78,
    0.38,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const double barWidth = 2.5;
    final double gap =
        (size.width - _bars.length * barWidth) / (_bars.length - 1);
    final double lineX = 1 + (size.width - 2) * line.clamp(0.0, 1.0);

    final Paint paint = Paint();
    double x = 0;
    for (final double fraction in _bars) {
      final double centre = x + barWidth / 2;
      paint.color = (centre - lineX).abs() <= 5 ? accent : track;
      final double height = fraction * size.height;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - height) / 2, barWidth, height),
          const Radius.circular(1.25),
        ),
        paint,
      );
      x += barWidth + gap;
    }

    paint.color = accent;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(lineX - 1, 0, 2, size.height),
        const Radius.circular(1),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) =>
      oldDelegate.line != line ||
      oldDelegate.accent != accent ||
      oldDelegate.track != track;
}
