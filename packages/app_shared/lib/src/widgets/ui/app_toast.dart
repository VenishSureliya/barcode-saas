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
/// because there is something to read and act on. A toast is never something
/// the person has to dismiss by hand.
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
      duration: error ? const Duration(seconds: 7) : const Duration(seconds: 3),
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
      title: _ToastSurface(title: title, description: description, tone: tone),
    ),
  );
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
