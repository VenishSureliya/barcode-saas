import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';

/// The app's one loading state: a hairline with a light travelling along it,
/// and a sentence saying what is being read.
///
/// A skeleton guesses at a layout and then throws it away; this says the truth -
/// something is being fetched - without pretending to know its shape. It keeps
/// the height the answer will need, so the page does not jump when it lands.
class LoadingTrace extends StatefulWidget {
  const LoadingTrace({
    required this.label,
    this.minHeight = 140,
    this.traceWidth = 240,
    super.key,
  });

  /// What is happening, in the person's words: "Reading the catalogue".
  final String label;

  final double minHeight;

  /// The rule stays a short measured line, not a full-width progress bar.
  final double traceWidth;

  @override
  State<LoadingTrace> createState() => _LoadingTraceState();
}

class _LoadingTraceState extends State<LoadingTrace>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = Motion.reduced(context);
    if (reduced && _running) {
      _running = false;
      _sweep.stop();
    } else if (!reduced && !_running) {
      _running = true;
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String label = busyLabel(widget.label);
    final String spoken = label.endsWith('…')
        ? label.substring(0, label.length - 1)
        : label;

    return Semantics(
      container: true,
      liveRegion: true,
      label: '$spoken. Loading.',
      child: ExcludeSemantics(
        child: SizedBox(
          height: widget.minHeight,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.traceWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _Trace(
                    animation: _sweep,
                    track: theme.colorScheme.border,
                    accent: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: Space.md),
                  Text(label, textAlign: TextAlign.center, style: theme.tiny),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Turns a busy sentence into a present-participle status ending in a real
/// ellipsis: "Reading the catalogue…", never "Reading the catalogue?".
///
/// Both [LoadingTrace] and [SplashScreen] display labels through this, so a
/// caller that forgets punctuation still shows a status rather than a question,
/// and an existing `...` becomes the typographic `…`.
String busyLabel(String label) {
  final String trimmed = label.trim();
  if (trimmed.isEmpty) return trimmed;
  if (trimmed.endsWith('…')) return trimmed;
  if (trimmed.endsWith('...')) {
    return '${trimmed.substring(0, trimmed.length - 3)}…';
  }
  if (trimmed.endsWith('?')) {
    return '${trimmed.substring(0, trimmed.length - 1)}…';
  }
  return '$trimmed…';
}

class _Trace extends StatelessWidget {
  const _Trace({
    required this.animation,
    required this.track,
    required this.accent,
  });

  final Animation<double> animation;
  final Color track;
  final Color accent;

  static ShapeDecoration _shape(Color color) => ShapeDecoration(
    color: color,
    shape: const RoundedSuperellipseBorder(
      borderRadius: BorderRadius.all(Radius.circular(2)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: DecoratedBox(decoration: _shape(track))),
          if (Motion.reduced(context))
            Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.32,
                child: DecoratedBox(decoration: _shape(accent)),
              ),
            )
          else
            AnimatedBuilder(
              animation: animation,
              builder: (BuildContext context, Widget? child) {
                // Travels from just outside the left edge to just outside the
                // right one, so the loop restarts while it is invisible.
                final double centre = -1.3 + 2.6 * animation.value;
                return Align(
                  alignment: Alignment(centre, 0),
                  child: FractionallySizedBox(widthFactor: 0.3, child: child),
                );
              },
              child: DecoratedBox(decoration: _shape(accent)),
            ),
        ],
      ),
    );
  }
}

/// A quiet inline mark for a control that is busy: three dots that breathe.
///
/// Used where the whole page is already drawn and only one action is waiting,
/// so a full [LoadingTrace] would be louder than the thing it describes.
class BusyDots extends StatefulWidget {
  const BusyDots({this.size = 4, this.color, super.key});

  final double size;
  final Color? color;

  @override
  State<BusyDots> createState() => _BusyDotsState();
}

class _BusyDotsState extends State<BusyDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = Motion.reduced(context);
    if (reduced && _running) {
      _running = false;
      _controller.stop();
    } else if (!reduced && !_running) {
      _running = true;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color dot = widget.color ?? ShadTheme.of(context).colorScheme.primary;

    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? child) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (int i = 0; i < 3; i++) ...<Widget>[
                if (i > 0) SizedBox(width: widget.size),
                _Dot(
                  size: widget.size,
                  color: dot.withValues(
                    alpha: Motion.reduced(context)
                        ? .55
                        : .25 + .75 * _wave(_controller.value, i),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// A soft travelling hump, so the dots read as one pulse rather than three
  /// independent blinks.
  double _wave(double t, int index) {
    final double phase = (t - index * 0.16) % 1.0;
    return phase < 0.5 ? phase * 2 : (1 - phase) * 2;
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color,
          shape: const RoundedSuperellipseBorder(
            borderRadius: BorderRadius.all(Radius.circular(999)),
          ),
        ),
      ),
    );
  }
}
