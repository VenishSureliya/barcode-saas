import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';
import '../theme/astryx_tokens.dart';

/// Renders the merged scan stream. Shared by every target so a scan reads the
/// same on desktop and on a phone.
class ScanHistoryList extends ConsumerWidget {
  const ScanHistoryList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<ScanEvent> events = ref.watch(scanHistoryProvider);

    if (events.isEmpty) {
      return const Center(child: Text('No scans yet'));
    }

    return ListView.separated(
      padding: const EdgeInsets.all(Astryx.space4),
      itemCount: events.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final ScanEvent event = events[index];
        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            event.source == ScanSource.gun
                ? Icons.qr_code_scanner
                : Icons.camera_alt_outlined,
            size: 20,
          ),
          title: Text(event.value),
          subtitle: Text(event.scannedAt.toIso8601String().substring(11, 19)),
          trailing: Text(event.source.name),
        );
      },
    );
  }
}
