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
  });

  final TokenGetter getAccessToken;
  final TokenRefresher refreshTokens;

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    bool auth = true,
    bool retryOn401 = true,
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

    http.Response res;
    final encoded = body == null ? null : jsonEncode(body);
    switch (method.toUpperCase()) {
      case 'GET':
        res = await http.get(uri, headers: headers);
        break;
      case 'POST':
        res = await http.post(uri, headers: headers, body: encoded);
        break;
      case 'PATCH':
        res = await http.patch(uri, headers: headers, body: encoded);
        break;
      case 'DELETE':
        res = await http.delete(uri, headers: headers, body: encoded);
        break;
      default:
        throw ApiException(400, 'bad_method', 'Unsupported method $method');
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
}
