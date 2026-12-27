import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_surface.dart';
import 'button_label.dart';
import 'dialog_close_button.dart';

/// Opens one of the app's dialogs with the shared motion contract.
///
/// shadcn's default dialog always fades and scales for 200 ms, even when the
/// platform asks for reduced motion. Every dialog in the app goes through here
/// instead: 180 ms fade and a 2 % settle normally, and no transition at all
/// under reduced motion.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final bool reduced = Motion.reduced(context);
  final List<AnimateEffect<dynamic>> animateIn = reduced
      ? const <AnimateEffect<dynamic>>[]
      : const <AnimateEffect<dynamic>>[
          FadeEffect(duration: Motion.base, curve: Motion.standard),
          ScaleEffect(
            begin: Offset(.98, .98),
            end: Offset(1, 1),
            duration: Motion.base,
            curve: Motion.standard,
          ),
        ];
  final List<AnimateEffect<dynamic>> animateOut = reduced
      ? const <AnimateEffect<dynamic>>[]
      : const <AnimateEffect<dynamic>>[
          FadeEffect(
            begin: 1,
            end: 0,
            duration: Motion.fast,
            curve: Motion.standard,
          ),
          ScaleEffect(
            begin: Offset(1, 1),
            end: Offset(.98, .98),
            duration: Motion.fast,
            curve: Motion.standard,
          ),
        ];

  return showShadDialog<T>(
    context: context,
    builder: builder,
    barrierDismissible: barrierDismissible,
    animateIn: animateIn,
    animateOut: animateOut,
  );
}

/// Asks before typed work is thrown away.
///
/// Every form that can close with unsaved edits goes through this one question
/// so the safe choice is worded the same everywhere: "Keep editing" stays,
/// "Discard" leaves. Returns true only when the person explicitly discards.
Future<bool> confirmDiscardChanges(
  BuildContext context, {
  String title = 'Discard changes?',
  String message = 'The changes you typed will be lost.',
  String keepLabel = 'Keep editing',
  String discardLabel = 'Discard',
}) async {
  final bool? discard = await showAppDialog<bool>(
    context: context,
    builder: (BuildContext context) => AppDialog(
      title: Semantics(header: true, child: Text(title)),
      description: Text(message),
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () => Navigator.of(context).pop(false),
          child: ButtonLabel(keepLabel),
        ),
        ShadButton.destructive(
          height: 48,
          onPressed: () => Navigator.of(context).pop(true),
          child: ButtonLabel(discardLabel),
        ),
      ],
    ),
  );
  return discard ?? false;
}

/// The app's dialog shell.
///
/// shadcn's [ShadDialog] paints its own [BoxDecoration], so its corners can
/// only be quarter circles. This keeps the same anatomy - title, description,
/// content, actions and a 48 px close control - but paints the surface with
/// [AppSurface], so the dialog matches the corner curve of every control inside
/// it.
///
/// The title and the actions stay put while tall content scrolls between them.
/// Below 400 px, or at large text, the actions stack full width so a pair of
/// buttons never squeezes a label.
class AppDialog extends StatelessWidget {
  const AppDialog({
    this.title,
    this.description,
    this.child,
    this.actions = const <Widget>[],
    this.maxWidth = 480,
    this.padding = const EdgeInsets.all(Space.xl),
    super.key,
  });

  final Widget? title;
  final Widget? description;
  final Widget? child;
  final List<Widget> actions;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final MediaQueryData media = MediaQuery.of(context);
    final double gutter = Space.lg;
    final double availableWidth = media.size.width - gutter * 2;
    final double width = maxWidth < availableWidth ? maxWidth : availableWidth;
    final double maxHeight =
        media.size.height - media.viewInsets.bottom - gutter * 2;
    // On a phone, or at large text, two 48 px buttons would squeeze their
    // labels; the actions stack full width instead.
    final bool stacked = width < 400 || media.textScaler.scale(14) > 19;

    return SafeArea(
      child: Padding(
        // Keep the dialog clear of the keyboard.
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Align(
          alignment: Alignment.center,
          child: SizedBox(
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: maxHeight > 0 ? maxHeight : media.size.height,
              ),
              child: AppSurface(
                clip: true,
                color: theme.colorScheme.card,
                borderColor: theme.colorScheme.border,
                radius: AppTheme.dialogRadius,
                child: Padding(
                  padding: padding,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                if (title case final Widget title)
                                  DefaultTextStyle.merge(
                                    style: theme.cardTitle.copyWith(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w400,
                                      letterSpacing: -0.6,
                                    ),
                                    child: title,
                                  ),
                                if (description case final Widget description)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: Space.sm,
                                    ),
                                    child: DefaultTextStyle.merge(
                                      style: theme.muted,
                                      child: description,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          const DialogCloseButton(),
                        ],
                      ),
                      if (child case final Widget child)
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(top: Space.lg),
                            child: child,
                          ),
                        ),
                      if (actions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Space.xl),
                          child: stacked
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  verticalDirection: VerticalDirection.up,
                                  spacing: Space.sm,
                                  children: actions,
                                )
                              : Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: Space.sm,
                                  runSpacing: Space.sm,
                                  children: actions,
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
