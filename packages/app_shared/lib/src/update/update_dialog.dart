import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/button_label.dart';
import 'update_service.dart';

/// The update prompt: what is new, how big it is, and one button that applies
/// the update - a small patch needs only a restart, a native release opens
/// Android's installer.
Future<void> showUpdateDialog(BuildContext context) {
  final UpdateStatus status = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(updateStatusProvider);
  final bool restart = status.phase == UpdatePhase.restartRequired;
  return showAppDialog<void>(
    context: context,
    builder: (BuildContext context) => AppDialog(
      title: Semantics(
        header: true,
        child: Text(
          restart ? 'Restart to finish the update' : 'Update available',
        ),
      ),
      description: Text(
        restart
            ? 'The update is downloaded. Restart GStock to apply it; nothing '
                  'is reinstalled.'
            : 'Download it now, or later from your account page.',
      ),
      maxWidth: 420,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: () => Navigator.of(context).pop(),
          child: const ButtonLabel('Later'),
        ),
      ],
      child: const UpdateCard(),
    ),
  );
}

/// Version, status line and one action. Used in the account panel and in the
/// update dialog, so there is one place to get the wording right.
///
/// One action at a time - "Check for updates" until a manifest is known, then
/// "Download and install" - so the card fits a 320 px phone without squeezing.
class UpdateCard extends ConsumerWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final UpdateStatus status = ref.watch(updateStatusProvider);
    if (status.phase == UpdatePhase.unsupported) return const SizedBox.shrink();

    final UpdateController controller = ref.read(updateStatusProvider.notifier);
    final UpdateManifest? manifest = status.manifest;
    final bool patch = status.patch;
    final bool waiting = manifest != null || patch;
    final String line = _statusLine(status);
    final List<ReleaseNote> pending =
        manifest?.notesSince(status.current?.code ?? 0) ??
        const <ReleaseNote>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // "Installed" once a newer build is on offer, so the two versions in
        // the card can never be mistaken for each other.
        Text(
          '${waiting ? 'Installed' : 'Version'} '
          '${status.current?.label ?? '...'}',
          style: theme.bodyStrong,
        ),
        if (line.isNotEmpty) ...<Widget>[
          const SizedBox(height: Space.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              line,
              style: theme.tiny.copyWith(
                color: status.phase == UpdatePhase.failed
                    ? theme.dangerText
                    : scheme.mutedForeground,
              ),
            ),
          ),
        ],
        if (!waiting) ...<Widget>[
          const SizedBox(height: Space.sm),
          ShadButton.outline(
            height: 48,
            enabled: !status.isBusy,
            onPressed: status.isBusy ? null : controller.check,
            child: ButtonLabel(
              status.phase == UpdatePhase.checking
                  ? 'Checking'
                  : 'Check for updates',
            ),
          ),
        ],
        if (waiting && status.phase != UpdatePhase.installing) ...<Widget>[
          if (pending.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.sm),
            if (pending.length > 1) ...<Widget>[
              Text(
                '${pending.length} updates in this install',
                style: theme.bodyStrong,
              ),
              const SizedBox(height: Space.xs),
            ],
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.sm,
              children: <Widget>[
                for (final ReleaseNote note in pending)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: <Widget>[
                      if (pending.length > 1)
                        Text(
                          note.label,
                          style: theme.tiny.copyWith(
                            color: scheme.mutedForeground,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (note.notes.isNotEmpty)
                        Text(note.notes, style: theme.tiny),
                    ],
                  ),
              ],
            ),
          ],
          if (status.phase == UpdatePhase.downloading && !patch) ...<Widget>[
            const SizedBox(height: Space.sm),
            ShadProgress(
              value: status.progress,
              minHeight: 4,
              semanticsLabel: 'Download progress',
              semanticsValue: '${(status.progress * 100).round()} percent',
            ),
          ],
          const SizedBox(height: Space.md),
          if (status.phase == UpdatePhase.restartRequired)
            ShadButton(
              height: 48,
              onPressed: controller.restart,
              child: const ButtonLabel('Restart app'),
            )
          else
            ShadButton(
              height: 48,
              enabled: !status.isBusy,
              onPressed: status.isBusy ? null : controller.install,
              child: ButtonLabel(
                status.phase == UpdatePhase.downloading
                    ? (patch
                          ? 'Downloading...'
                          : 'Downloading ${(status.progress * 100).round()}%')
                    : patch && status.phase == UpdatePhase.available
                    ? 'Download update'
                    : status.phase == UpdatePhase.ready
                    ? 'Install update'
                    : 'Download and install',
              ),
            ),
        ],
      ],
    );
  }

  static String _statusLine(UpdateStatus status) {
    final String size = status.manifest?.sizeLabel ?? '';
    final String weight = size.isEmpty ? '' : ' ($size)';
    return switch (status.phase) {
      UpdatePhase.unsupported || UpdatePhase.idle => '',
      UpdatePhase.checking => 'Checking for updates...',
      UpdatePhase.upToDate => 'You are on the latest version.',
      UpdatePhase.available =>
        status.patch
            ? status.message ??
                  'A small update is ready. Download it and restart GStock; '
                      'nothing is reinstalled.'
            : status.message ??
                  'Version ${status.manifest?.versionName}+${status.manifest?.versionCode}'
                      ' is ready$weight',
      UpdatePhase.downloading =>
        status.patch
            ? status.message ?? 'Downloading the update...'
            : status.background
            ? 'Downloading in the background, so Install is one tap.'
            : 'Downloading, do not close the app.',
      UpdatePhase.ready =>
        'Ready to install$weight. You can keep using the app.',
      UpdatePhase.installing => status.message ?? 'Android is installing it.',
      UpdatePhase.restartRequired =>
        'Update downloaded. Restart GStock to apply it - no reinstall needed.',
      UpdatePhase.failed => status.message ?? 'Could not check for updates.',
    };
  }
}

/// Separator plus [UpdateCard], or nothing at all where the updater cannot run,
/// so the account panel has no dangling divider on the web build.
class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(updateStatusProvider).phase == UpdatePhase.unsupported) {
      return const SizedBox.shrink();
    }
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(height: Space.lg),
        ShadSeparator.horizontal(margin: EdgeInsets.zero),
        SizedBox(height: Space.lg),
        UpdateCard(),
      ],
    );
  }
}

/// Checks once per launch and opens the prompt the first time an update is
/// found. A dismissal is respected for the rest of the session.
class UpdateWatcher extends ConsumerStatefulWidget {
  const UpdateWatcher({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends ConsumerState<UpdateWatcher>
    with WidgetsBindingObserver {
  bool _prompted = false;

  @override
  void initState() {
    super.initState();
    // The install permission lives in Settings, so returning from it is the
    // signal that the waiting hand-off can continue.
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(updateStatusProvider.notifier).check();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final UpdateController controller = ref.read(
        updateStatusProvider.notifier,
      );
      controller.resumeInstall();
      // Wi-Fi may have appeared while the app was in the background, so the
      // download that waited for it can start now.
      controller.prefetch();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UpdateStatus>(updateStatusProvider, (
      UpdateStatus? previous,
      UpdateStatus next,
    ) {
      if (_prompted) return;
      if (next.phase != UpdatePhase.available &&
          next.phase != UpdatePhase.restartRequired) {
        return;
      }
      _prompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showUpdateDialog(context);
      });
    });
    return widget.child;
  }
}
