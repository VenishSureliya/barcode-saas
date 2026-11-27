import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const MobileApp());
}

class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scanning SaaS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const MobileScanScreen(),
    );
  }
}

/// Native mobile shell.
///
/// The camera path is stubbed here on purpose: `mobile_scanner` will call
/// [ScanService.reportCameraScan], and Bluetooth gun input will arrive through
/// the same service, so screens never branch on the input device.
class MobileScanScreen extends StatefulWidget {
  const MobileScanScreen({super.key});

  @override
  State<MobileScanScreen> createState() => _MobileScanScreenState();
}

class _MobileScanScreenState extends State<MobileScanScreen> {
  final AppConfig _config = AppConfig.fromEnvironment();
  final ScanServiceController _scans = ScanServiceController();
  final List<ScanEvent> _history = <ScanEvent>[];
  final TextEditingController _input = TextEditingController();
  StreamSubscription<ScanEvent>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = _scans.scans.listen((ScanEvent event) {
      if (!mounted) {
        return;
      }
      setState(() => _history.insert(0, event));
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    unawaited(_scans.dispose());
    _input.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    if (raw.trim().isEmpty) {
      return;
    }
    _scans.reportGunScan(raw);
    _input.clear();
  }

  /// Placeholder for the camera pipeline: same event, same stream.
  void _simulateCameraScan() {
    final String code = 'DEMO${DateTime.now().millisecondsSinceEpoch % 10000}';
    _scans.reportCameraScan(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanning SaaS — mobile')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('Version: ${_config.versionLabel}'),
            const SizedBox(height: 16),
            TextField(
              controller: _input,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Scan gun input',
              ),
              onSubmitted: _submit,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _simulateCameraScan,
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Simulate camera scan'),
            ),
            const SizedBox(height: 16),
            Expanded(child: ScanHistory(events: _history)),
          ],
        ),
      ),
    );
  }
}

/// Shared presentation of the merged scan stream.
class ScanHistory extends StatelessWidget {
  const ScanHistory({required this.events, super.key});

  final List<ScanEvent> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return const Center(child: Text('No scans yet'));
    }
    return ListView.separated(
      itemCount: events.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final ScanEvent event = events[index];
        return ListTile(
          dense: true,
          leading: Icon(
            event.source == ScanSource.gun
                ? Icons.qr_code_scanner
                : Icons.camera_alt_outlined,
            size: 20,
          ),
          title: Text(event.value),
          trailing: Text(event.source.name),
        );
      },
    );
  }
}
