import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import 'update_service.dart';

/// The build number below the wordmark, replaced by an amber chip once a newer
/// build is published. The chip is the whole update flow in one tap: download,
/// verify, hand to Android's installer.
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

    if (manifest == null) {
      if (installed == null) return const SizedBox.shrink();
      return Text(installed, style: theme.tiny);
    }

    final bool dark = theme.brightness == Brightness.dark;
    final Color foreground = dark ? BrandColor.amberOnDark : BrandColor.amber;
    final Color surface = dark
        ? BrandColor.amberSurfaceOnDark
        : BrandColor.amberSurface;
    final String label = status.phase == UpdatePhase.downloading
        ? 'Downloading ${(status.progress * 100).round()}%'
        : status.phase == UpdatePhase.installing
        ? 'Installing...'
        : 'Update available';

    return Semantics(
      button: true,
      label: label,
      enabled: !status.isBusy,
      excludeSemantics: true,
      onTap: status.isBusy
          ? null
          : ref.read(updateStatusProvider.notifier).install,
      child: MouseRegion(
        cursor: status.isBusy
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: status.isBusy
              ? null
              : ref.read(updateStatusProvider.notifier).install,
          child: Container(
            padding: const EdgeInsets.fromLTRB(7, 5, 9, 5),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: foreground.withValues(alpha: 0.25)),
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
      ),
    );
  }
}
