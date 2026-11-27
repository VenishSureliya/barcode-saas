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

/// Backend client. Auth is wired in through `tokenProvider` when sessions
/// exist; nothing else in the app needs to know how the token is obtained.
final Provider<ApiClient> apiClientProvider = Provider<ApiClient>((ref) {
  final ApiClient client = ApiClient(
    baseUrl: ref.watch(appConfigProvider).apiBaseUrl,
  );
  ref.onDispose(client.close);
  return client;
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
