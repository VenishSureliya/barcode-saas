import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Light/dark choice for the demo. Defaults to light; the top-bar toggle flips
/// it. (Persisting the choice is part of the backend work, not this demo.)
final NotifierProvider<DarkModeNotifier, bool> darkModeProvider =
    NotifierProvider<DarkModeNotifier, bool>(DarkModeNotifier.new);

class DarkModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool dark) => state = dark;

  void toggle() => state = !state;
}

/// Build-time configuration, resolved once for the whole app.
final Provider<AppConfig> appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

/// The single scan pipeline. Disposed when the scope it lives in is torn down.
final Provider<ScanServiceController> scanServiceProvider =
    Provider<ScanServiceController>((ref) {
      final ScanServiceController service = ScanServiceController();
      ref.onDispose(service.dispose);
      return service;
    });

/// A barcode read from the phone's central scan button, waiting for the till
/// to put it in the basket.
///
/// Each offer gets its own id rather than being keyed by the code: scanning the
/// same label twice is two scans, and the till has to hear both.
class SaleScanIntent {
  const SaleScanIntent({required this.id, required this.value});

  final int id;
  final String value;
}

/// Scans taken from the bottom bar before Cart has had a chance to read them.
///
/// The queue lives outside the screens so the central scan action works from
/// anywhere in the app: it offers the code, the shell opens the till, and the
/// till drains the queue into the basket once the catalogue is ready.
class PendingSaleScans extends Notifier<List<SaleScanIntent>> {
  int _next = 0;

  @override
  List<SaleScanIntent> build() => const <SaleScanIntent>[];

  void offer(String raw) {
    final String value = normaliseBarcode(raw);
    if (value.isEmpty) return;
    state = <SaleScanIntent>[
      ...state,
      SaleScanIntent(id: ++_next, value: value),
    ];
  }

  void clear() => state = const <SaleScanIntent>[];
}

final NotifierProvider<PendingSaleScans, List<SaleScanIntent>>
pendingSaleScansProvider =
    NotifierProvider<PendingSaleScans, List<SaleScanIntent>>(
      PendingSaleScans.new,
    );

/// Newest-first scan history for the current session.
final NotifierProvider<ScanHistoryNotifier, List<ScanEvent>>
scanHistoryProvider = NotifierProvider<ScanHistoryNotifier, List<ScanEvent>>(
  ScanHistoryNotifier.new,
);

class ScanHistoryNotifier extends Notifier<List<ScanEvent>> {
  @override
  List<ScanEvent> build() {
    final subscription = ref.watch(scanServiceProvider).scans.listen((
      ScanEvent event,
    ) {
      state = <ScanEvent>[event, ...state];
    });
    ref.onDispose(subscription.cancel);
    return const <ScanEvent>[];
  }
}

/// Whether the developer interface is showing instead of the business app.
///
/// It is a separate shell, not a sixth tab: a platform administrator looks at
/// every tenant, which is nothing like running one. The web entry point seeds
/// this from the URL (`#console`), so the interface has an address of its own
/// and no business user ever sees it in the navigation.
class DeveloperConsole extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;

  void close() => state = false;
}

final NotifierProvider<DeveloperConsole, bool> developerConsoleProvider =
    NotifierProvider<DeveloperConsole, bool>(DeveloperConsole.new);
