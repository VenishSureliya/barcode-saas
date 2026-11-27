import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const WebApp());
}

class WebApp extends StatelessWidget {
  const WebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scanning SaaS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const ScanConsole(),
    );
  }
}

/// Desktop/web shell of the shared app.
///
/// Everything below the layout is shared with the mobile target through
/// `package:app_core`; only the navigation chrome is expected to differ.
class ScanConsole extends StatefulWidget {
  const ScanConsole({super.key});

  @override
  State<ScanConsole> createState() => _ScanConsoleState();
}

class _ScanConsoleState extends State<ScanConsole> {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scanning SaaS — desktop')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('API: ${_config.apiBaseUrl}'),
                  const SizedBox(height: 4),
                  Text('Version: ${_config.versionLabel}'),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _input,
                    autofocus: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Scan input',
                      helperText: 'A USB/Bluetooth gun types here and presses '
                          'Enter. Type a code to test.',
                    ),
                    onSubmitted: _submit,
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: ScanHistory(events: _history)),
        ],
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
    final ThemeData theme = Theme.of(context);
    if (events.isEmpty) {
      return const Center(child: Text('No scans yet'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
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
          title: Text(event.value, style: theme.textTheme.bodyLarge),
          trailing: Text(event.source.name),
        );
      },
    );
  }
}
