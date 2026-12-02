import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'app_surface.dart';

/// Shows a toast in the app's squircle surface.
///
/// [ShadToast] paints its own [BoxDecoration], so its background is made
/// transparent here and the surface is painted by [AppSurface] inside it. The
/// message, the close control and the padding come from one place, so every
/// toast in the app is the same shape.
void showAppToast(
  BuildContext context, {
  required String title,
  String? description,
  bool destructive = false,
}) {
  ShadToaster.of(context).show(
    ShadToast(
      // The wrapper paints the surface, so the toast's own chrome steps aside.
      padding: EdgeInsets.zero,
      backgroundColor: const Color(0x00000000),
      border: ShadBorder.none,
      radius: BorderRadius.zero,
      shadows: const <BoxShadow>[],
      closeIcon: const SizedBox.shrink(),
      title: _ToastSurface(
        title: title,
        description: description,
        destructive: destructive,
      ),
    ),
  );
}

class _ToastSurface extends StatelessWidget {
  const _ToastSurface({
    required this.title,
    this.description,
    required this.destructive,
  });

  final String title;
  final String? description;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Color surface = destructive
        ? theme.colorScheme.destructive
        : theme.colorScheme.background;
    final Color foreground = destructive
        ? theme.colorScheme.destructiveForeground
        : theme.fg;

    return AppSurface(
      color: surface,
      borderColor: destructive
          ? foreground.withValues(alpha: .25)
          : theme.colorScheme.border,
      padding: const EdgeInsets.fromLTRB(
        Space.xl,
        Space.lg,
        Space.sm,
        Space.lg,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.bodyStrong.copyWith(color: foreground),
                ),
                if (description case final String text)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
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
          const SizedBox(width: Space.xs),
          _ToastClose(foreground: foreground),
        ],
      ),
    );
  }
}

class _ToastClose extends StatelessWidget {
  const _ToastClose({required this.foreground});

  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        label: 'Dismiss',
        child: ShadIconButton.ghost(
          width: 48,
          height: 48,
          icon: Icon(LucideIcons.x, size: 16, color: foreground),
          onPressed: () => ShadToaster.of(context).hide(),
        ),
      ),
    );
  }
}
