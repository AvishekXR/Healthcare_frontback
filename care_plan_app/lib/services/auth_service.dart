import 'dart:async';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/clinician.dart';
import 'backend_api.dart';

/// Singleton authentication state. Owns the current Clinician + JWT, and
/// the idle-timeout watchdog that auto-logs-out per HIPAA §164.312(a)(2)(iii).
///
/// Two modes:
///   * Live (when `AppConfig.apiBaseUrl` is set): POSTs username + password
///     to FastAPI's `/auth/login`, stores the JWT in memory and pushes it
///     into [BackendApi] so every subsequent request is authenticated.
///   * Stub (no backend URL): checks against the demo credentials seeded
///     in `.env`. Used for offline UI development.
///
/// Token storage is **memory-only**. We never persist the JWT to disk,
/// localStorage, or shared_preferences — that's the HIPAA-friendlier
/// posture for a workstation-grade web/mobile client.
class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  Clinician? _user;
  String? _accessToken;
  int? _expiresInSeconds;
  DateTime? _sessionStartedAt;
  Timer? _idleTimer;
  bool _signingIn = false;
  String? _lastError;

  Clinician? get currentUser => _user;
  String? get accessToken => _accessToken;
  int? get expiresInSeconds => _expiresInSeconds;
  bool get isAuthenticated => _user != null;
  bool get signingIn => _signingIn;
  String? get lastError => _lastError;
  DateTime? get sessionStartedAt => _sessionStartedAt;

  /* ------------------ Demo credentials (stub mode) ------------------ */

  /// Pulled from `.env`. Empty in live mode (when `BACKEND_API_URL` is set).
  /// Keyed by lowercase username (== email when the demo entry is an email).
  Map<String, DemoUser> get _demoUsers {
    if (AppConfig.apiEnabled) return const {};
    return {for (final u in AppConfig.demoUsers) u.email.toLowerCase(): u};
  }

  /// Exposed read-only for the LoginScreen's demo card.
  List<({String username, String password, String fullName, String role})>
      get demoCredentials {
    return _demoUsers.values
        .map((u) => (
              username: u.email,
              password: u.password,
              fullName: u.fullName,
              role: u.role,
            ))
        .toList();
  }

  /* ------------------ Login ------------------ */

  /// Sign in with username + password.
  ///
  /// In live mode this matches the FastAPI `LoginRequest` schema exactly:
  ///     {"username": "...", "password": "..."}
  /// and consumes the `LoginResponse`:
  ///     {"access_token","token_type","expires_in","user":{"id","username"}}
  Future<bool> signIn(
      {required String username, required String password}) async {
    _signingIn = true;
    _lastError = null;
    notifyListeners();

    try {
      final ok = AppConfig.apiEnabled
          ? await _signInLive(username, password)
          : await _signInStub(username, password);
      if (ok) {
        _sessionStartedAt = DateTime.now();
        _resetIdleTimer();
      }
      return ok;
    } catch (e) {
      if (e is BackendException) {
        _lastError = _humanize(e);
      } else {
        _lastError = 'Sign-in failed: $e';
      }
      dev.log('signIn error: $e', name: 'AuthService');
      return false;
    } finally {
      _signingIn = false;
      notifyListeners();
    }
  }

  String _humanize(BackendException e) {
    if (e.isUnauthorized) return 'Invalid username or password.';
    if (e.statusCode == 423) {
      return 'Account locked. Try again later or contact your admin.';
    }
    if (e.error == 'timeout') {
      return 'Backend did not respond in time. Check that the API is reachable.';
    }
    if (e.error == 'network') {
      return 'Cannot reach the backend. Check that FastAPI is running at ${AppConfig.apiBaseUrl}.';
    }
    return e.message;
  }

  Future<bool> _signInStub(String username, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    final demo = _demoUsers[username.trim().toLowerCase()];
    if (demo == null || demo.password != password) {
      _lastError = 'Invalid username or password.';
      return false;
    }
    _user = Clinician(
      id: 'cli_demo_${username.trim().toLowerCase().hashCode.toRadixString(36)}',
      username: username.trim().toLowerCase(),
      displayName: demo.fullName,
      role: demo.role,
      lastLoginAt: DateTime.now(),
    );
    _accessToken = 'stub.${DateTime.now().millisecondsSinceEpoch}';
    _expiresInSeconds = 3600;
    BackendApi.instance.setBearerToken(_accessToken);
    return true;
  }

  Future<bool> _signInLive(String username, String password) async {
    final body = await BackendApi.instance.post(
      AppConfig.authLoginPath,
      body: {
        'username': username.trim(),
        'password': password,
      },
      timeout: const Duration(seconds: 20),
    );

    final token = body['access_token'] as String?;
    if (token == null || token.isEmpty) {
      _lastError = 'Login response missing access_token.';
      return false;
    }
    _accessToken = token;
    _expiresInSeconds = (body['expires_in'] as num?)?.toInt();
    final userJson = body['user'] as Map<String, dynamic>? ?? const {};
    _user = Clinician.fromJson(userJson, roleHint: 'caregiver');
    BackendApi.instance.setBearerToken(_accessToken);
    return true;
  }

  /* ------------------ Logout ------------------ */

  Future<void> signOut({String reason = 'user'}) async {
    if (_user == null) return;
    _user = null;
    _accessToken = null;
    _expiresInSeconds = null;
    _sessionStartedAt = null;
    _stopIdleTimer();
    BackendApi.instance.setBearerToken(null);
    notifyListeners();
    // FastAPI is stateless wrt JWTs (no /auth/logout endpoint exposed in
    // the API_ENDPOINTS docs) — simply discarding the token is sufficient.
    dev.log('signed out (reason=$reason)', name: 'AuthService');
  }

  /* ------------------ Idle-timeout watchdog ------------------ */

  void touch() {
    if (_user == null) return;
    _resetIdleTimer();
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(
      Duration(minutes: AppConfig.idleLogoutMinutes),
      () => signOut(reason: 'idle'),
    );
  }

  void _stopIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = null;
  }
}
