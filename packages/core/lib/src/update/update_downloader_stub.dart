import 'package:http/http.dart' as http;

import 'update_failure.dart';
import 'update_manifest.dart';

/// Web builds never install anything, so the download step cannot exist there.
/// Same signature as the `dart:io` version, so callers stay platform-neutral.
class UpdateDownloader {
  const UpdateDownloader({http.Client? client});

  void close() {}

  Future<String> download(
    UpdateManifest manifest, {
    required String directory,
    void Function(double progress)? onProgress,
  }) async {
    throw const UpdateFailure('Updates install from the Android app only.');
  }
}
