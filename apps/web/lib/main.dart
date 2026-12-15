import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Future<void> main() async {
  // A real address per page, not a `#` fragment: `/inventory/product/<id>` is
  // what the browser shows, what a refresh reopens and what a colleague can be
  // sent. Cloudflare answers every unknown path with the app shell
  // (`web/_redirects`), so a deep link loads instead of 404-ing.
  usePathUrlStrategy();
  // Read the address before the app starts. Signing in mounts a Navigator of
  // its own, which reports `/` and would otherwise overwrite the link before
  // the signed-in router is built.
  final String startupLocation = Uri.base.path;
  trimIconFonts();
  final bool ready = await startBackend();
  runApp(
    ProviderScope(
      child: WebApp(
        backendReady: ready,
        openConsole: Uri.base.fragment == 'console',
        startupLocation: startupLocation,
      ),
    ),
  );
}

class WebApp extends ConsumerStatefulWidget {
  const WebApp({
    this.backendReady = true,
    this.openConsole = false,
    this.startupLocation,
    super.key,
  });

  /// False when the build carried no Supabase credentials; the app then says
  /// so instead of failing on the first query.
  final bool backendReady;

  /// Set by the entry point when the address was `…/#console`, so the developer
  /// interface has a link of its own instead of being reachable only from the
  /// account dialog.
  final bool openConsole;

  /// The page the browser opened, for the first router.
  final String? startupLocation;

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
          ? AuthGate(startupLocation: widget.startupLocation)
          : const BackendMissingScreen(),
    );
  }
}
