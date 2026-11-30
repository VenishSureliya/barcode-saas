import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Light/dark choice for the demo. Defaults to light; the top-bar toggle flips
/// it. (Persisting the choice is part of the backend work, not this demo.)
final NotifierProvider<DarkModeNotifier, bool> darkModeProvider =
    NotifierProvider<DarkModeNotifier, bool>(DarkModeNotifier.new);

class DarkModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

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
