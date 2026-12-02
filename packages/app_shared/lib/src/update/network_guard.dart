/// Whether a background download would cost mobile data.
///
/// The updater only pre-fetches on an unmetered link. Android exposes the
/// active interfaces through `dart:io`; web builds have no updater at all.
library;

export 'network_guard_stub.dart' if (dart.library.io) 'network_guard_io.dart';
