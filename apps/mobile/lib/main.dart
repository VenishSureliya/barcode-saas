import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> main() async {
  trimIconFonts();
  final bool ready = await startBackend();
  runApp(ProviderScope(child: MobileApp(backendReady: ready)));
}

class MobileApp extends ConsumerWidget {
  const MobileApp({this.backendReady = true, super.key});

  /// False when the build carried no Supabase credentials; the app then says
  /// so instead of failing on the first query.
  final bool backendReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ref.watch(darkModeProvider)
        ? AppTheme.dark()
        : AppTheme.light();

    return ShadApp(
      title: 'GStock',
      theme: theme,
      darkTheme: theme,
      home: backendReady
          ? const PermissionGate(child: UpdateWatcher(child: AuthGate()))
          : const BackendMissingScreen(),
    );
  }
}
