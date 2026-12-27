import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final bool dark = await DarkModeStore().read();
  trimIconFonts();
  final bool ready = await startBackend();
  runApp(
    ProviderScope(
      overrides: [
        darkModeProvider.overrideWith(() => DarkModeNotifier.seeded(dark)),
      ],
      child: MobileApp(backendReady: ready),
    ),
  );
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
      builder: (BuildContext context, Widget? child) => AppPlatformChrome(
        brightness: theme.brightness,
        child: child ?? const SizedBox.shrink(),
      ),
      home: backendReady
          ? const PermissionGate(child: UpdateWatcher(child: AuthGate()))
          : const BackendMissingScreen(),
    );
  }
}
