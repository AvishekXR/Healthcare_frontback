/// The logged-in clinician.
///
/// Mirrors the FastAPI `AuthMeResponse` / `LoginResponse.user` shape:
///     {"id": "...", "username": "..."}
///
/// The backend is single-tenant and exposes only id + username. Anything
/// else the UI shows (full name, role, last_login_at) is derived locally
/// or pulled from `assessment.demographics.*` when relevant — never sent
/// over the auth boundary.
class Clinician {
  final String id;
  final String username;

  /// Optional client-side enrichment. Demo mode (.env) sets this; the
  /// live backend doesn't return it. Never persisted server-side.
  final String? displayName;
  final String? role;
  final DateTime? lastLoginAt;

  const Clinician({
    required this.id,
    required this.username,
    this.displayName,
    this.role,
    this.lastLoginAt,
  });

  String get fullName => displayName ?? username;

  String get initials {
    final src = displayName?.trim().isNotEmpty == true
        ? displayName!.trim()
        : username.trim();
    if (src.isEmpty) return '?';
    final parts = src.split(RegExp(r'[\s.@_-]+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return src.substring(0, src.length.clamp(0, 2)).toUpperCase();
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length.clamp(0, 2)).toUpperCase();
    }
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get roleLabel {
    switch (role) {
      case 'admin':
        return 'Administrator';
      case 'clinician':
        return 'Clinician';
      case 'caregiver':
        return 'Caregiver';
      case 'auditor':
        return 'Auditor';
      default:
        return role ?? 'Caregiver';
    }
  }

  factory Clinician.fromJson(Map<String, dynamic> json, {String? roleHint}) {
    return Clinician(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      displayName: json['full_name'] as String? ?? json['display_name'] as String?,
      role: (json['role'] as String?) ?? roleHint,
      lastLoginAt: json['last_login_at'] == null
          ? null
          : DateTime.tryParse(json['last_login_at'].toString()),
    );
  }
}
