/// Shared domain logic for every app target.
///
/// This package is intentionally free of Flutter imports so the same models
/// and services can later be reused by a Dart backend, CLI tools or tests.
library;

export 'src/config/app_config.dart';
export 'src/models/scan_event.dart';
export 'src/services/api_client.dart';
export 'src/services/keyboard_wedge_parser.dart';
export 'src/services/scan_service.dart';
export 'src/update/update_downloader.dart';
export 'src/update/update_manifest.dart';
