import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() => runApp(const ProviderScope(child: MobileApp()));

class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ShadApp(
      title: 'Scanning SaaS',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const MobileHome(),
    );
  }
}

/// Native mobile shell. Camera scanning will call `reportCameraScan` on the
/// same service, so this screen does not change when that lands.
class MobileHome extends ConsumerWidget {
  const MobileHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppShell(
      title: 'Scanning SaaS',
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const GunScanField(label: 'Scan gun input'),
            const SizedBox(height: Space.md),
            ShadButton(
              onPressed: () => ref
                  .read(scanServiceProvider)
                  .reportCameraScan(
                    'DEMO${DateTime.now().millisecondsSinceEpoch.remainder(10000)}',
                  ),
              child: const Text('Simulate camera scan'),
            ),
            const SizedBox(height: Space.lg),
            const Expanded(child: ScanHistoryList()),
          ],
        ),
      ),
    );
  }
}
