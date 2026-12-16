import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.code, this.message);

  final int statusCode;
  final String code;
  final String message;

  @override
  String toString() => 'ApiException($statusCode $code): $message';
}

typedef TokenGetter = Future<String?> Function();
typedef TokenRefresher = Future<bool> Function();

class ApiClient {
  ApiClient({
    required this.getAccessToken,
    required this.refreshTokens,
    this.timeout = defaultTimeout,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  /// Cap for every outbound HTTP call so cold start cannot hang forever.
  static const Duration defaultTimeout = Duration(seconds: 12);

  final TokenGetter getAccessToken;
  final TokenRefresher refreshTokens;
  final Duration timeout;
  final http.Client _http;

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = true,
    bool retryOn401 = true,
    Duration? requestTimeout,
  }) async {
    final uri = Uri.parse('${ApiConfig.v1}$path').replace(queryParameters: query);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth) {
      final token = await getAccessToken();
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    final encoded = body == null ? null : jsonEncode(body);
    late final http.Response res;
    try {
      res = await _send(method, uri, headers: headers, body: encoded)
          .timeout(requestTimeout ?? timeout);
    } on TimeoutException {
      throw ApiException(408, 'timeout', 'Request timed out');
    }

    if (res.statusCode == 401 && auth && retryOn401) {
      final ok = await refreshTokens();
      if (ok) {
        return request(
          method,
          path,
          body: body,
          query: query,
          auth: auth,
          retryOn401: false,
          requestTimeout: requestTimeout,
        );
      }
    }

    if (res.statusCode == 204) {
      return {};
    }

    Map<String, dynamic> json = {};
    if (res.body.isNotEmpty) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        json = decoded;
      }
    }

    if (res.statusCode >= 400) {
      final err = json['error'] as Map<String, dynamic>?;
      throw ApiException(
        res.statusCode,
        err?['code'] as String? ?? 'error',
        err?['message'] as String? ?? 'Request failed',
      );
    }

    return json;
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    required Map<String, String> headers,
    String? body,
  }) {
    switch (method.toUpperCase()) {
      case 'GET':
        return _http.get(uri, headers: headers);
      case 'POST':
        return _http.post(uri, headers: headers, body: body);
      case 'PATCH':
        return _http.patch(uri, headers: headers, body: body);
      case 'DELETE':
        return _http.delete(uri, headers: headers, body: body);
      default:
        throw ApiException(400, 'bad_method', 'Unsupported method $method');
    }
  }
}
