import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'update_failure.dart';
import 'update_manifest.dart';

/// Downloads an APK and refuses to hand back anything that does not match the
/// SHA-256 in the manifest.
///
/// A 17 MB file is hashed as it streams in, so nothing is buffered in memory
/// twice and a bad or truncated download is deleted before it can be installed.
class UpdateDownloader {
  UpdateDownloader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  void close() => _client.close();

  Future<String> download(
    UpdateManifest manifest, {
    required String directory,
    void Function(double progress)? onProgress,
  }) async {
    final Directory dir = Directory(directory);
    await dir.create(recursive: true);
    final File target = File(
      '${dir.path}/${manifest.versionName}-${manifest.versionCode}.apk',
    );

    final http.StreamedResponse response;
    try {
      response = await _client.send(
        http.Request('GET', Uri.parse(manifest.apkUrl)),
      );
    } on Exception {
      throw const UpdateFailure(
        'Cannot reach the update server. Check your connection.',
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateFailure('The update server answered ${response.statusCode}.');
    }

    final int total = response.contentLength ?? 0;
    final _DigestSink sink = _DigestSink();
    final ByteConversionSink hash = sha256.startChunkedConversion(sink);
    final IOSink file = target.openWrite();
    int received = 0;

    try {
      await for (final List<int> chunk in response.stream) {
        file.add(chunk);
        hash.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      hash.close();
      await file.flush();
      await file.close();
    } on Exception {
      await file.close();
      await _discard(target);
      throw const UpdateFailure(
        'The download was interrupted. Try again on a better connection.',
      );
    }

    if (sink.value?.toString() != manifest.sha256) {
      await _discard(target);
      throw const UpdateFailure(
        'The downloaded file did not match its fingerprint, so it was deleted.',
      );
    }

    onProgress?.call(1);
    return target.path;
  }

  static Future<void> _discard(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Nothing else to do: an orphan in the cache is harmless.
    }
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
