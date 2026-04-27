import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

/// Thin wrapper over `package:http` that talks to the FastAPI backend.
///
/// Responsibilities:
///   • Auto-prepends `AppConfig.apiBaseUrl` to every path.
///   • Auto-attaches `Authorization: Bearer <jwt>` when a token is set.
///   • Encodes JSON bodies, decodes JSON responses, surfaces the standard
///     `{error, message, trace_id}` envelope as a typed [BackendException].
///   • Single retry on 5xx with short backoff.
///   • Default timeout per call (configurable per request).
class BackendApi {
  BackendApi._();
  static final BackendApi instance = BackendApi._();

  /// In-memory bearer token. Set by AuthService on login, cleared on logout.
  /// Never persisted to disk — HIPAA prefers session-bound credentials.
  String? _bearerToken;

  void setBearerToken(String? token) {
    _bearerToken = token;
  }

  String? get bearerToken => _bearerToken;

  /// Whether the FastAPI base URL is configured. Screens use this to decide
  /// between live calls and the in-memory stub.
  bool get isConfigured => AppConfig.apiEnabled;

  /* ---------------- Public verbs ---------------- */

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final res = await _send(
      method: 'GET',
      path: path,
      query: query,
      timeout: timeout,
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final res = await _send(
      method: 'POST',
      path: path,
      body: body,
      timeout: timeout,
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final res = await _send(
      method: 'PATCH',
      path: path,
      body: body,
      timeout: timeout,
    );
    return _decode(res);
  }

  /* ---------------- Internals ---------------- */

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = AppConfig.apiBaseUrl;
    if (base.isEmpty) {
      throw const BackendException(
        statusCode: 0,
        error: 'unconfigured',
        message:
            'BACKEND_API_URL is not set in .env — FastAPI calls cannot be made.',
      );
    }
    final raw = '${base.replaceAll(RegExp(r'/+\$'), '')}$path';
    final uri = Uri.parse(raw);
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: {...uri.queryParameters, ...query});
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) headers['Content-Type'] = 'application/json';
    final token = _bearerToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<http.Response> _send({
    required String method,
    required String path,
    Object? body,
    Map<String, String>? query,
    required Duration timeout,
  }) async {
    final uri = _uri(path, query);
    final hasBody = body != null;
    final encoded = hasBody ? jsonEncode(body) : null;
    final headers = _headers(jsonBody: hasBody);

    Future<http.Response> attempt() async {
      switch (method) {
        case 'GET':
          return http.get(uri, headers: headers).timeout(timeout);
        case 'POST':
          return http
              .post(uri, headers: headers, body: encoded)
              .timeout(timeout);
        case 'PATCH':
          return http
              .patch(uri, headers: headers, body: encoded)
              .timeout(timeout);
        case 'DELETE':
          return http.delete(uri, headers: headers).timeout(timeout);
        default:
          throw BackendException(
            statusCode: 0,
            error: 'bad_method',
            message: 'Unsupported HTTP method: $method',
          );
      }
    }

    http.Response res;
    try {
      res = await attempt();
      // Single retry on 5xx — masks transient gateway hiccups.
      if (res.statusCode >= 500 && res.statusCode < 600) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        res = await attempt();
      }
    } on TimeoutException {
      throw BackendException(
        statusCode: 0,
        error: 'timeout',
        message: 'Request to $method $path timed out.',
      );
    } catch (e) {
      throw BackendException(
        statusCode: 0,
        error: 'network',
        message: 'Network error calling $method $path: $e',
      );
    }

    dev.log('${res.statusCode} $method $path', name: 'BackendApi');
    return res;
  }

  Map<String, dynamic> _decode(http.Response res) {
    final body = res.body;
    Map<String, dynamic>? parsed;
    if (body.isNotEmpty) {
      try {
        final raw = jsonDecode(body);
        if (raw is Map<String, dynamic>) parsed = raw;
      } catch (_) {
        // Leave parsed null; we'll surface a generic decode error if needed.
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return parsed ?? const <String, dynamic>{};
    }

    // Backend's uniform error envelope: {error, message, trace_id}.
    final err = parsed?['error']?.toString() ?? 'http_${res.statusCode}';
    final msg = parsed?['message']?.toString() ??
        parsed?['detail']?.toString() ??
        body;
    final traceId = parsed?['trace_id']?.toString();
    throw BackendException(
      statusCode: res.statusCode,
      error: err,
      message: msg,
      traceId: traceId,
    );
  }
}

class BackendException implements Exception {
  final int statusCode;
  final String error;
  final String message;
  final String? traceId;

  const BackendException({
    required this.statusCode,
    required this.error,
    required this.message,
    this.traceId,
  });

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 422;

  @override
  String toString() {
    final t = traceId == null ? '' : ' (trace=$traceId)';
    return 'BackendException [$statusCode $error]: $message$t';
  }
}
