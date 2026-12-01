import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> main() async {
  trimIconFonts();
  final bool ready = await startBackend();
  runApp(
    ProviderScope(
      child: WebApp(
        backendReady: ready,
        openConsole: Uri.base.fragment == 'console',
      ),
    ),
  );
}

class WebApp extends ConsumerStatefulWidget {
  const WebApp({this.backendReady = true, this.openConsole = false, super.key});

  /// False when the build carried no Supabase credentials; the app then says
  /// so instead of failing on the first query.
  final bool backendReady;

  /// Set by the entry point when the address was `…/#console`, so the developer
  /// interface has a link of its own instead of being reachable only from the
  /// account dialog.
  final bool openConsole;

  @override
  ConsumerState<WebApp> createState() => _WebAppState();
}

class _WebAppState extends ConsumerState<WebApp> {
  @override
  void initState() {
    super.initState();
    if (!widget.openConsole) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(developerConsoleProvider.notifier).open();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ref.watch(darkModeProvider)
        ? AppTheme.dark()
        : AppTheme.light();

    return ShadApp(
      title: 'GStock',
      theme: theme,
      darkTheme: theme,
      home: widget.backendReady
          ? const AuthGate()
          : const BackendMissingScreen(),
    );
  }
}
