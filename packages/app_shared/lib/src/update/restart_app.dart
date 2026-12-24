/// Closes the running process so the next launch cold-starts a downloaded
/// Shorebird patch. Implemented per platform.
library;

export 'restart_app_stub.dart' if (dart.library.io) 'restart_app_io.dart';
