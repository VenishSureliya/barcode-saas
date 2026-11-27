import 'dart:convert';

import 'package:http/http.dart' as http;

/// Raised when the backend answers with a non-2xx status code.
class ApiException implements Exception {
  const ApiException(this.statusCode, this.message, {this.body});

  final int statusCode;
  final String message;
  final Object? body;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Thin JSON-over-HTTP client shared by the web and mobile apps.
///
/// Auth is injected through [tokenProvider] so the same client serves a
/// signed-out, signed-in or impersonated (support) session.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? httpClient,
    this.tokenProvider,
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final Future<String?> Function()? tokenProvider;
  final http.Client _http;

  Future<Map<String, dynamic>> getJson(String path) => _send('GET', path);

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, Object?> body,
  ) =>
      _send('POST', path, body: body);

  Future<void> close() async => _http.close();

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'accept': 'application/json',
      'content-type': 'application/json',
      if (tokenProvider != null) ...await _authHeaders(),
    };

    final response = switch (method) {
      'GET' => await _http.get(uri, headers: headers),
      'POST' => await _http.post(
          uri,
          headers: headers,
          body: jsonEncode(body ?? const <String, Object?>{}),
        ),
      _ => throw ArgumentError.value(method, 'method'),
    };

    final Object? decoded = response.body.isEmpty
        ? null
        : jsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        'Request failed: $method $path',
        body: decoded,
      );
    }

    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return <String, dynamic>{'data': decoded};
  }

  Future<Map<String, String>> _authHeaders() async {
    final token = await tokenProvider?.call();
    if (token == null || token.isEmpty) {
      return const <String, String>{};
    }
    return <String, String>{'authorization': 'Bearer $token'};
  }
}
