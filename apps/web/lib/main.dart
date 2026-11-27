import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const ProviderScope(child: WebApp()));

class WebApp extends StatelessWidget {
  const WebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Scanning SaaS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const DesktopHome(),
    );
  }
}

/// Desktop shell: platform chrome only. Screens, state and domain logic live
/// in `app_shared` / `app_core` so mobile stays identical.
class DesktopHome extends ConsumerWidget {
  const DesktopHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppConfig config = ref.watch(appConfigProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Scanning SaaS')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(Astryx.space5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${config.apiBaseUrl}  ·  ${config.versionLabel}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: Astryx.space4),
                  const GunScanField(
                    helperText: 'A scan gun types here and presses Enter',
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          const Expanded(child: ScanHistoryList()),
        ],
      ),
    );
  }
}
