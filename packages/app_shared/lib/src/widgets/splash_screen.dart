import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'brand_mark.dart';
import 'ui/loading_trace.dart';

/// The launch state while a session, business or permission is being read.
///
/// Deliberately quiet: the brand lockup centered on the app's paper, with one
/// short fade for the whole block. There is no drawing rule, no stagger and no
/// looping bar; those made the old splash feel like a second app loading in
/// front of the first.
class SplashScreen extends StatefulWidget {
  const SplashScreen({required this.label, super.key});

  /// What is happening, in the person's words.
  final String label;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: Motion.slow,
  );
  late final Animation<double> _opacity = _fade.drive(
    CurveTween(curve: Motion.standard),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _fade.value = 1;
    } else if (!_started) {
      _started = true;
      _fade.forward();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String label = busyLabel(widget.label);

    return ColoredBox(
      color: theme.colorScheme.background,
      child: Center(
        child: FadeTransition(
          opacity: _opacity,
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox(width: 190, child: BrandMark(size: 40)),
                const SizedBox(height: Space.xl),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
