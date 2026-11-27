import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() => runApp(const ProviderScope(child: WebApp()));

class WebApp extends StatelessWidget {
  const WebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ShadApp(
      title: 'Scanning SaaS',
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
    final ShadThemeData theme = ShadTheme.of(context);

    return AppShell(
      title: 'Scanning SaaS',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${config.apiBaseUrl}  ·  ${config.versionLabel}',
                    style: theme.textTheme.muted,
                  ),
                  const SizedBox(height: Space.lg),
                  const GunScanField(
                    helperText: 'A scan gun types here and presses Enter',
                  ),
                ],
              ),
            ),
          ),
          const ShadSeparator.vertical(),
          const Expanded(child: ScanHistoryList()),
        ],
      ),
    );
  }
}
