import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// Pull to refresh with the page itself under the finger.
///
/// The stock refresh spinner hovers over the content. Here the whole page moves
/// down with the drag, which opens a gap above it; the instruction lives in
/// that gap, uncovered as it grows. On release the page either closes again
/// (the pull was short) or stays open while [onRefresh] runs, then closes once
/// the new rows are in.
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

  /// How far the page stays down while the new rows load. A single line has
  /// room to sit centred in the gap instead of crowding the content edge.
  static const double _hold = 64;

  /// A hard stop, so a long drag cannot push the page off the window.
  static const double _maxPull = 168;

  double _offset = 0;
  bool _dragging = false;
  bool _refreshing = false;
  bool _reduced = false;

  /// Drives the page back up, or down to its held position.
  late final AnimationController _settle;

  /// Types the three dots while a refresh is in flight.
  late final AnimationController _dots;

  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this)
      ..addListener(_onSettleTick)
      ..addStatusListener(_onSettleStatus);
    _dots = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = Motion.reduced(context);
    if (reduced) {
      if (_dots.isAnimating) _dots.stop();
      if (_settle.isAnimating) {
        // Reduced motion can be switched on mid-settle. Snap to the target
        // instead of leaving the page frozen between two offsets.
        _settle.stop();
        _offset = _to;
        if (_to == 0) _refreshing = false;
      }
    } else if (_refreshing && !_dots.isAnimating) {
      _dots.repeat();
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _settle.dispose();
    _dots.dispose();
    super.dispose();
  }

  void _onSettleTick() {
    final double t = Motion.standard.transform(_settle.value);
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
      if (!_reduced) _dots.repeat();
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
    _dots.stop();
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
    final bool showLabel = _offset > 0.5 || _refreshing;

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
          if (showLabel)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: _offset,
              // The label is attached to the page: as the gap opens it rises
              // out from under the content, and it sinks back as the gap
              // closes.
              child: IgnorePointer(
                child: ClipRect(
                  child: Opacity(
                    // Fade in over the last third of the pull so a tiny motion
                    // does not flash a clipped line.
                    opacity: (_offset / 48).clamp(0.0, 1.0).toDouble(),
                    child: Center(
                      child: _Instruction(
                        progress: progress,
                        refreshing: _refreshing,
                        dots: _dots,
                        reduced: _reduced,
                      ),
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

/// The instruction in the gap above the page.
class _Instruction extends StatelessWidget {
  const _Instruction({
    required this.progress,
    required this.refreshing,
    required this.dots,
    required this.reduced,
  });

  /// 0 at rest, 1 at the release threshold.
  final double progress;
  final bool refreshing;
  final Animation<double> dots;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String label = refreshing
        ? 'Refreshing'
        : progress >= 1
        ? 'Release to refresh'
        : 'Pull to refresh';

    return Semantics(
      container: true,
      liveRegion: refreshing,
      label: label,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(label, style: theme.tiny),
            if (refreshing) _TypingDots(animation: dots, reduced: reduced),
          ],
        ),
      ),
    );
  }
}

/// Three dots that type themselves one after another while the page reloads.
///
/// Each dot keeps its space when hidden, so the line does not shift as they
/// appear. Reduced motion shows them all at once.
class _TypingDots extends StatelessWidget {
  const _TypingDots({required this.animation, required this.reduced});

  final Animation<double> animation;
  final bool reduced;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = ShadTheme.of(context).tiny;

    Widget dot(double opacity) => Opacity(
      opacity: opacity,
      child: Text('.', style: style),
    );

    if (reduced) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[dot(1), dot(1), dot(1)],
      );
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (int i = 0; i < 3; i++)
              dot((animation.value * 4 - i).clamp(0.0, 1.0).toDouble()),
          ],
        );
      },
    );
  }
}
