import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central configuration. All sensitive / environment-specific values are
/// pulled from `.env` (gitignored). The file is bundled as a Flutter asset
/// and parsed once during `main()` via `dotenv.load()`.
///
/// HIPAA note: client-side env vars are NOT cryptographic secrets — anyone
/// with the build artifact can read them. Real secrets (DB passwords, JWT
/// signing keys, AWS access keys) MUST stay server-side in AWS Secrets
/// Manager / Lambda env vars and never appear here.
class AppConfig {
  AppConfig._();

  /* ---------------- Helpers ---------------- */

  static String _s(String key, [String fallback = '']) =>
      dotenv.maybeGet(key) ?? fallback;

  static int _i(String key, int fallback) {
    final raw = dotenv.maybeGet(key);
    return raw == null ? fallback : (int.tryParse(raw) ?? fallback);
  }

  /* ---------------- S3 (HIPAA-compliant, SSE-KMS encrypted) ---------------- */

  static String get s3BucketName => _s('AWS_S3_BUCKET');
  static String get s3Region => _s('AWS_REGION', 'us-east-1');

  /// HTTPS base URL for direct (presigned) reads of the bucket.
  static String get s3BucketUrl => s3BucketName.isEmpty
      ? ''
      : 'https://$s3BucketName.s3.$s3Region.amazonaws.com';

  /// KMS Customer Managed Key ARN used for SSE-KMS on every PHI object.
  static String get s3KmsKeyArn => _s('AWS_KMS_KEY_ARN');
  static String get s3KmsKeyId => _s('AWS_KMS_KEY_ID');

  /* ---------------- Lambda (S3 presign for raw audio/PDF storage) ---------------- */

  static String get backendBaseUrl => _s('BACKEND_BASE_URL');
  static String get s3PresignPath => _s('S3_PRESIGN_PATH', '/presign');

  /* ---------------- FastAPI backend (RDS Postgres + pipeline) ---------------- */

  /// Base URL for the FastAPI service (e.g. `http://127.0.0.1:8002`).
  /// All non-S3 traffic — auth, patients, intake, reassessment,
  /// status polling, review, signed-pdf registration — goes here.
  static String get apiBaseUrl => _s('BACKEND_API_URL');

  /* ---------------- Auth (Lambda-only — legacy) ---------------- */

  static String get authBaseUrl => _s('AUTH_BASE_URL');
  static String get authLoginPath => _s('AUTH_LOGIN_PATH', '/auth/login');
  static String get authMePath => _s('AUTH_ME_PATH', '/auth/me');
  static String get authRefreshPath =>
      _s('AUTH_REFRESH_PATH', '/auth/refresh');
  static String get authLogoutPath => _s('AUTH_LOGOUT_PATH', '/auth/logout');

  /// HIPAA Security Rule §164.312(a)(2)(iii) — automatic session termination.
  static int get idleLogoutMinutes => _i('IDLE_LOGOUT_MINUTES', 15);

  /* ---------------- Demo credentials (stub-mode login) ---------------- */

  /// Read-only structured view used by AuthService while `authBaseUrl` is
  /// empty. When the auth Lambda is wired, AuthService ignores this list.
  static List<DemoUser> get demoUsers {
    return [
      _demo('DEMO_ADMIN_EMAIL', 'DEMO_ADMIN_PASSWORD', 'DEMO_ADMIN_NAME',
          'admin'),
      _demo('DEMO_DOCTOR_EMAIL', 'DEMO_DOCTOR_PASSWORD', 'DEMO_DOCTOR_NAME',
          'clinician'),
      _demo('DEMO_NURSE_EMAIL', 'DEMO_NURSE_PASSWORD', 'DEMO_NURSE_NAME',
          'clinician'),
    ].whereType<DemoUser>().toList();
  }

  static DemoUser? _demo(
      String emailKey, String pwKey, String nameKey, String role) {
    final email = _s(emailKey);
    final password = _s(pwKey);
    final name = _s(nameKey);
    if (email.isEmpty || password.isEmpty || name.isEmpty) return null;
    return DemoUser(
        email: email, password: password, fullName: name, role: role);
  }

  /* ---------------- Feature flags ---------------- */

  /// True once the Lambda S3 presign URL is set.
  static bool get backendEnabled => backendBaseUrl.isNotEmpty;

  /// True once the FastAPI URL is set. When true the AuthService and
  /// PatientRepository hit the live backend; otherwise they fall back to
  /// the demo stub for offline UI work.
  static bool get apiEnabled => apiBaseUrl.isNotEmpty;

  /// True if either FastAPI or the legacy auth Lambda is set.
  static bool get authEnabled => apiEnabled || authBaseUrl.isNotEmpty;
}

/// Value object representing a demo credential row from `.env`.
class DemoUser {
  final String email;
  final String password;
  final String fullName;
  final String role;
  const DemoUser({
    required this.email,
    required this.password,
    required this.fullName,
    required this.role,
  });
}
