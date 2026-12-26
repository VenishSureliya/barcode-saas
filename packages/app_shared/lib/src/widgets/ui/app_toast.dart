import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../shell/bottom_bar.dart';
import 'app_surface.dart';

/// What a toast is telling the person.
///
/// The tone is not decoration: it says whether the thing they asked for
/// happened. Blue is the app's voice, the same blue used for a live control;
/// red is reserved for a refusal, and never used to celebrate anything.
enum AppToastTone { info, success, error }

/// Shows a toast in the app's squircle surface.
///
/// [ShadToast] paints its own [BoxDecoration], so its background is made
/// transparent here and the surface is painted by [AppSurface] inside it. The
/// message and padding come from one place, so every toast in the app is the
/// same shape.
///
/// A confirmation clears itself after three seconds; a refusal stays longer
/// because there is something to read and act on. Any toast can also be swiped
/// left or right: it follows the finger, then glides off in that direction and
/// fades. Touching it pauses the idle timer so it cannot disappear mid-swipe.
void showAppToast(
  BuildContext context, {
  required String title,
  String? description,
  AppToastTone tone = AppToastTone.info,
}) {
  final bool error = tone == AppToastTone.error;
  final bool reduced = Motion.reduced(context);
  final Size size = MediaQuery.sizeOf(context);
  final bool phone = size.width < 640;
  final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
  // A phone toast sits above the tab bar (or the keyboard when it is open),
  // never on top of the navigation.
  final double bottom = phone
      ? (keyboard > 0
                    ? keyboard
                    : MediaQuery.viewPaddingOf(context).bottom +
                          BottomBar.heightOf(context))
                .clamp(0, double.infinity) +
            Space.md
      : MediaQuery.viewPaddingOf(context).bottom + Space.lg;

  ShadToaster.of(context).show(
    ShadToast(
      // A phone reads the bottom edge; a desktop keeps the corner out of the
      // way of the page.
      alignment: phone ? Alignment.bottomCenter : Alignment.bottomRight,
      offset: Offset(Space.lg, bottom),
      // The surface owns the idle timer so a drag can pause it; the toaster's
      // own timer is parked out of the way and only cleared by hide().
      duration: const Duration(days: 1),
      // The in and out entrances must share one total duration. ShadToaster's
      // hide future is cancelled if the rebuilt effect list changes it, which
      // would leave an invisible toast covering the bottom controls.
      animateIn: reduced
          ? const <AnimateEffect<dynamic>>[]
          : const <AnimateEffect<dynamic>>[
              FadeEffect(duration: Motion.base, curve: Motion.standard),
              SlideEffect(
                begin: Offset(0, .06),
                end: Offset.zero,
                duration: Motion.base,
                curve: Motion.standard,
              ),
            ],
      animateOut: reduced
          ? const <AnimateEffect<dynamic>>[]
          : const <AnimateEffect<dynamic>>[
              FadeEffect(
                begin: 1,
                end: 0,
                duration: Motion.base,
                curve: Motion.standard,
              ),
            ],
      // The wrapper paints the surface, so the toast's own chrome steps aside.
      padding: EdgeInsets.zero,
      backgroundColor: const Color(0x00000000),
      border: ShadBorder.none,
      radius: BorderRadius.zero,
      shadows: const <BoxShadow>[],
      closeIcon: const SizedBox.shrink(),
      title: _SwipeableToast(
        key: UniqueKey(),
        title: title,
        description: description,
        tone: tone,
        autoHide: error
            ? const Duration(seconds: 7)
            : const Duration(seconds: 3),
      ),
    ),
  );
}

/// The toast body with a horizontal swipe-to-dismiss gesture.
///
/// Dragging moves the surface one-for-one under the finger. Releasing past a
/// third of its width, or with enough sideways velocity, carries it out in
/// that direction and fades it near the end of the trip; a shorter drag settles
/// back to rest. The idle timer pauses while the finger is down.
class _SwipeableToast extends StatefulWidget {
  const _SwipeableToast({
    required this.title,
    this.description,
    required this.tone,
    required this.autoHide,
    super.key,
  });

  final String title;
  final String? description;
  final AppToastTone tone;
  final Duration autoHide;

  @override
  State<_SwipeableToast> createState() => _SwipeableToastState();
}

enum _SwipePhase { idle, dragging, returning, dismissing }

class _SwipeableToastState extends State<_SwipeableToast>
    with SingleTickerProviderStateMixin {
  static const double _dismissFraction = 0.35;
  static const double _flingVelocity = 650;

  late final AnimationController _settle = AnimationController(vsync: this);
  Timer? _autoHide;
  _SwipePhase _phase = _SwipePhase.idle;
  double _offset = 0;
  double _opacity = 1;
  double _width = 0;
  double _startOffset = 0;
  double _targetOffset = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _settle.addListener(_tick);
    _settle.addStatusListener(_settled);
    _armAutoHide();
  }

  @override
  void dispose() {
    _autoHide?.cancel();
    _settle.dispose();
    super.dispose();
  }

  void _armAutoHide() {
    _autoHide?.cancel();
    _autoHide = Timer(widget.autoHide, () {
      if (!mounted ||
          _phase == _SwipePhase.dragging ||
          _phase == _SwipePhase.dismissing) {
        return;
      }
      ShadToaster.maybeOf(context)?.hide();
    });
  }

  void _tick() {
    if (!mounted) return;
    setState(() {
      if (_phase == _SwipePhase.dismissing) {
        // Travel first, then fade as it leaves the edge.
        final double travel = Curves.easeOutCubic.transform(_settle.value);
        _offset = _startOffset + (_targetOffset - _startOffset) * travel;
        _opacity =
            1 -
            const Interval(
              0.28,
              1,
              curve: Curves.easeIn,
            ).transform(_settle.value);
      } else if (_phase == _SwipePhase.returning) {
        final double back = Motion.emphasized.transform(_settle.value);
        _offset = _startOffset * (1 - back);
        _opacity = 1;
      }
    });
  }

  void _settled(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_phase == _SwipePhase.dismissing) {
      _finish();
    } else if (_phase == _SwipePhase.returning) {
      setState(() {
        _phase = _SwipePhase.idle;
        _offset = 0;
        _opacity = 1;
      });
      _armAutoHide();
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    _autoHide?.cancel();
    ShadToaster.maybeOf(context)?.hide(animate: false);
  }

  void _onDragStart(DragStartDetails details) {
    if (_phase == _SwipePhase.dismissing || _finished) return;
    _settle.stop();
    _autoHide?.cancel();
    setState(() => _phase = _SwipePhase.dragging);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (_phase != _SwipePhase.dragging) return;
    setState(() => _offset += details.delta.dx);
  }

  void _onDragEnd(DragEndDetails details) {
    if (_phase != _SwipePhase.dragging) return;
    final double velocity = details.primaryVelocity ?? 0;
    final double width = _width > 0 ? _width : 320;
    final double? direction = velocity.abs() >= _flingVelocity
        ? velocity.sign
        : _offset.abs() >= width * _dismissFraction
        ? _offset.sign
        : null;
    if (direction != null && direction != 0) {
      _dismiss(direction);
    } else {
      _returnToRest();
    }
  }

  void _onDragCancel() {
    if (_phase == _SwipePhase.dragging) _returnToRest();
  }

  void _dismiss(double direction) {
    if (Motion.reduced(context)) {
      _finish();
      return;
    }
    setState(() {
      _phase = _SwipePhase.dismissing;
      _startOffset = _offset;
      _targetOffset = direction * (_width + 64);
    });
    _settle
      ..duration = Motion.slow
      ..forward(from: 0);
  }

  void _returnToRest() {
    if (Motion.reduced(context)) {
      setState(() {
        _phase = _SwipePhase.idle;
        _offset = 0;
        _opacity = 1;
      });
      _armAutoHide();
      return;
    }
    setState(() {
      _phase = _SwipePhase.returning;
      _startOffset = _offset;
    });
    _settle
      ..duration = Motion.base
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _width = constraints.maxWidth;
        return IgnorePointer(
          ignoring: _phase == _SwipePhase.dismissing,
          child: Listener(
            onPointerDown: (PointerDownEvent event) {
              if (_phase == _SwipePhase.dismissing || _finished) return;
              _autoHide?.cancel();
            },
            onPointerUp: (PointerUpEvent event) {
              if (_phase == _SwipePhase.idle) _armAutoHide();
            },
            onPointerCancel: (PointerCancelEvent event) {
              if (_phase == _SwipePhase.idle) _armAutoHide();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: _onDragStart,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: _onDragCancel,
              child: Opacity(
                opacity: _opacity.clamp(0, 1),
                child: Transform.translate(
                  offset: Offset(_offset, 0),
                  child: _ToastSurface(
                    title: widget.title,
                    description: widget.description,
                    tone: widget.tone,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ToastSurface extends StatelessWidget {
  const _ToastSurface({
    required this.title,
    this.description,
    required this.tone,
  });

  final String title;
  final String? description;
  final AppToastTone tone;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool error = tone == AppToastTone.error;

    final Color accent = error ? scheme.destructive : scheme.primary;
    final Color foreground = error ? scheme.destructiveForeground : theme.fg;

    return Semantics(
      liveRegion: true,
      container: true,
      child: AppSurface(
        color: error ? scheme.destructive : scheme.card,
        borderColor: error ? foreground.withValues(alpha: .25) : scheme.border,
        clip: true,
        padding: EdgeInsets.zero,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // The tone's one mark: a rule down the edge, the same stroke the
              // rest of the app uses to lead a block.
              Container(width: 3, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.lg,
                    Space.md,
                    Space.lg,
                    Space.md,
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        switch (tone) {
                          AppToastTone.success => LucideIcons.circleCheck,
                          AppToastTone.error => LucideIcons.circleAlert,
                          AppToastTone.info => LucideIcons.circleHelp,
                        },
                        size: 17,
                        color: accent,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              title,
                              style: theme.bodyStrong.copyWith(
                                color: foreground,
                              ),
                            ),
                            if (description case final String text)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  text,
                                  style: theme.tiny.copyWith(
                                    color: foreground.withValues(alpha: .9),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
