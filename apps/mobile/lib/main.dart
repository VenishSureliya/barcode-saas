import 'package:app_shared/app_shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ProviderScope(child: MobileApp()));

class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    // `touch: true` selects Astryx's coarse-pointer type ramp.
    return MaterialApp(
      title: 'Scanning SaaS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(touch: true),
      darkTheme: AppTheme.dark(touch: true),
      home: const MobileHome(),
    );
  }
}

/// Native mobile shell. Camera scanning will call `reportCameraScan` on the
/// same service, so this screen does not change when that lands.
class MobileHome extends ConsumerWidget {
  const MobileHome({super.key});

  void _simulateCameraScan(BuildContext context, WidgetRef ref) {
    final String code =
        'DEMO${DateTime.now().millisecondsSinceEpoch.remainder(10000)}';
    ref.read(scanServiceProvider).reportCameraScan(code);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanning SaaS')),
      body: Padding(
        padding: const EdgeInsets.all(Astryx.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const GunScanField(label: 'Scan gun input'),
            const SizedBox(height: Astryx.space3),
            FilledButton.icon(
              onPressed: () => _simulateCameraScan(context, ref),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Simulate camera scan'),
            ),
            const SizedBox(height: Astryx.space4),
            const Expanded(child: ScanHistoryList()),
          ],
        ),
      ),
    );
  }
}
