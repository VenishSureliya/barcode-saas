import 'package:app_shared/app_shared.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Kept alive for the whole session: disposing it would switch the semantics
/// tree off again for assistive technology.
SemanticsHandle? _webSemantics;

/// The handle [main] is holding, once the app has started.
SemanticsHandle? get heldWebSemantics => _webSemantics;

/// Turns Flutter Web's semantics tree on before the first frame, so screen
/// readers do not have to activate the hidden accessibility placeholder first.
SemanticsHandle startWebSemantics() =>
    SemanticsBinding.instance.ensureSemantics();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _webSemantics = startWebSemantics();
  // A real address per page, not a `#` fragment: `/inventory/product/<id>` is
  // what the browser shows, what a refresh reopens and what a colleague can be
  // sent. Cloudflare answers every unknown path with the app shell
  // (`web/_redirects`), so a deep link loads instead of 404-ing.
  usePathUrlStrategy();
  // Read the address before the app starts. Signing in mounts a Navigator of
  // its own, which reports `/` and would otherwise overwrite the link before
  // the signed-in router is built.
  final String startupLocation = Uri.base.path;
  final bool dark = await DarkModeStore().read();
  trimIconFonts();
  final bool ready = await startBackend();
  runApp(
    ProviderScope(
      overrides: [
        darkModeProvider.overrideWith(() => DarkModeNotifier.seeded(dark)),
      ],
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
      builder: (BuildContext context, Widget? child) => AppPlatformChrome(
        brightness: theme.brightness,
        child: child ?? const SizedBox.shrink(),
      ),
      home: widget.backendReady
          ? AuthGate(startupLocation: widget.startupLocation)
          : const BackendMissingScreen(),
    );
  }
}
