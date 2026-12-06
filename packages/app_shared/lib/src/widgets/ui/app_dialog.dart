import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_surface.dart';
import 'dialog_close_button.dart';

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
