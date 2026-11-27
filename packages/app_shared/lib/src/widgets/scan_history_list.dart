import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../providers/app_providers.dart';
import '../theme/app_theme.dart';

/// Renders the merged scan stream. Shared by every target so a scan reads the
/// same on desktop and on a phone.
class ScanHistoryList extends ConsumerWidget {
  const ScanHistoryList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ScanEvent> events = ref.watch(scanHistoryProvider);
    final ShadThemeData theme = ShadTheme.of(context);

    if (events.isEmpty) {
      return Center(child: Text('No scans yet', style: theme.textTheme.muted));
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xl,
        vertical: Space.lg,
      ),
      itemCount: events.length,
      separatorBuilder: (_, _) => const ShadSeparator.horizontal(
        margin: EdgeInsets.symmetric(vertical: Space.sm),
      ),
      itemBuilder: (BuildContext context, int index) {
        final ScanEvent event = events[index];
        return Row(
          children: <Widget>[
            Expanded(child: Text(event.value, style: theme.textTheme.p)),
            Text(_clock(event.scannedAt), style: theme.textTheme.muted),
            const SizedBox(width: Space.sm),
            ShadBadge.secondary(child: Text(event.source.name)),
          ],
        );
      },
    );
  }

  static String _clock(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}
