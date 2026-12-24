import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/ui/app_pressable.dart';
import 'update_service.dart';

/// The build number below the wordmark, replaced by an amber chip once a newer
/// build or Dart patch is published. The chip is the whole update flow in one
/// tap: download, then restart or - for a native release - Android's installer.
///
/// Amber, not red: an update is worth acting on, not a problem. Red keeps its
/// meaning everywhere else in the app.
class VersionChip extends ConsumerWidget {
  const VersionChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpdateStatus status = ref.watch(updateStatusProvider);
    if (status.phase == UpdatePhase.unsupported) return const SizedBox.shrink();

    final ShadThemeData theme = ShadTheme.of(context);
    final UpdateManifest? manifest = status.manifest;
    final String? installed = status.current?.label;

    if (manifest == null && !status.patch) {
      if (installed == null) return const SizedBox.shrink();
      return Text(installed, style: theme.tiny);
    }

    final bool dark = theme.brightness == Brightness.dark;
    final Color foreground = dark ? BrandColor.amberOnDark : BrandColor.amber;
    final Color surface = dark
        ? BrandColor.amberSurfaceOnDark
        : BrandColor.amberSurface;
    final String label = switch (status.phase) {
      UpdatePhase.downloading =>
        status.patch
            ? 'Updating...'
            : status.background
            ? 'Preparing ${(status.progress * 100).round()}%'
            : 'Downloading ${(status.progress * 100).round()}%',
      UpdatePhase.ready => 'Install update',
      UpdatePhase.installing => 'Installing...',
      UpdatePhase.restartRequired => 'Restart to update',
      _ => 'Update available',
    };

    return AppPressable(
      onTap: () {
        final UpdateController controller = ref.read(
          updateStatusProvider.notifier,
        );
        if (status.phase == UpdatePhase.restartRequired) {
          controller.restart();
        } else {
          controller.install();
        }
      },
      enabled: !status.isBusy,
      label: label,
      builder: (BuildContext context, PressableState state) {
        return ConstrainedBox(
          // The pill is small by design; the target around it is not.
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              padding: const EdgeInsets.fromLTRB(7, 5, 9, 5),
              decoration: ShapeDecoration(
                color: surface,
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(999),
                  color: state.focused
                      ? theme.colorScheme.ring
                      : foreground.withValues(alpha: 0.25),
                  width: state.focused ? 2 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(LucideIcons.download, size: 11, color: foreground),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.tiny.copyWith(
                        color: foreground,
                        fontSize: 11,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
