import 'package:flutter/material.dart';

/// A patient (resident) record.
///
/// Mirrors the FastAPI `PatientDetailResponse` / `PatientListItem`:
///     {
///       "patient_id": "000333000",           // 9-digit ACES ID
///       "preferred_name": "Peter",
///       "facility_id": "facility-001",
///       "assessment": {                       // 200+ structured fields
///         "demographics": { "client_name": "...", "dob": "...", ... },
///         "vitals": { ... },
///         "medications": { ... }
///       },
///       "created_at": "...", "updated_at": "...",
///       "updated_by": "...",
///       "template_version": "WAC-388-76-615-v2024",
///       "latest_run_status": "complete"
///     }
///
/// To minimise UI churn, the existing getters used across the app
/// (`firstName`, `lastName`, `dateOfBirth`, `mrn`, `primaryLanguage`,
/// `providerName`, `avatarColor`, …) remain as derived properties. They
/// pull from `preferred_name` + `assessment.demographics.*` when available
/// and fall back to safe defaults so the patient cards render either way.
class Patient {
  /// 9-digit ACES ID (the canonical primary key on the backend).
  final String patientId;

  /// Optional human-friendly name ("Peter" — not the legal name).
  final String? preferredName;

  /// Facility identifier (set by the backend, may be null in dev).
  final String? facilityId;

  /// The full structured care-plan JSON. Empty `{}` until intake runs.
  final Map<String, dynamic> assessment;

  /// Latest run state for the home-list badge:
  ///     none | queued | running | waiting_review | complete | failed
  final String? latestRunStatus;

  final String? templateVersion;
  final String? updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Per-app client-side notes (NOT sent to backend; not part of the API).
  /// Populated in stub mode, ignored in live mode.
  final String? notes;

  /// Documents + recordings are convenience client-side lists (the backend
  /// does not model them as separate resources — files live in S3, with
  /// run metadata in `pipeline_runs`). They stay in memory only.
  final List<CareDocument> documents;
  final List<VoiceRecording> recordings;

  Patient({
    required this.patientId,
    this.preferredName,
    this.facilityId,
    Map<String, dynamic>? assessment,
    this.latestRunStatus,
    this.templateVersion,
    this.updatedBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.notes,
    List<CareDocument>? documents,
    List<VoiceRecording>? recordings,
  })  : assessment = assessment ?? <String, dynamic>{},
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        documents = documents ?? [],
        recordings = recordings ?? [];

  /* ---------------- Backend (de)serialization ---------------- */

  factory Patient.fromJson(Map<String, dynamic> json) {
    return Patient(
      patientId: (json['patient_id'] ?? '').toString(),
      preferredName: json['preferred_name'] as String?,
      facilityId: json['facility_id'] as String?,
      assessment: (json['assessment'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{},
      latestRunStatus: json['latest_run_status'] as String?,
      templateVersion: json['template_version'] as String?,
      updatedBy: json['updated_by'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
              DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
              DateTime.now(),
    );
  }

  Map<String, dynamic> toCreateBody() => {
        'patient_id': patientId,
        if (preferredName != null && preferredName!.isNotEmpty)
          'preferred_name': preferredName,
        if (facilityId != null && facilityId!.isNotEmpty)
          'facility_id': facilityId,
      };

  Patient copyWith({
    String? preferredName,
    String? facilityId,
    Map<String, dynamic>? assessment,
    String? latestRunStatus,
    String? templateVersion,
    String? updatedBy,
    DateTime? updatedAt,
    String? notes,
    List<CareDocument>? documents,
    List<VoiceRecording>? recordings,
  }) {
    return Patient(
      patientId: patientId,
      preferredName: preferredName ?? this.preferredName,
      facilityId: facilityId ?? this.facilityId,
      assessment: assessment ?? this.assessment,
      latestRunStatus: latestRunStatus ?? this.latestRunStatus,
      templateVersion: templateVersion ?? this.templateVersion,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      notes: notes ?? this.notes,
      documents: documents ?? this.documents,
      recordings: recordings ?? this.recordings,
    );
  }

  /* ---------------- Compatibility shims used across the UI ---------------- */

  /// Legacy alias used by older screens.
  String get id => patientId;

  /// The patient's ACES ID. Backend has no separate MRN column — the
  /// 9-digit ACES ID **is** the unique identifier per docs/API_ENDPOINTS.md
  /// ("Patient ID = ACES ID. Always 9 digits."). The legacy `mrn` getter
  /// is retained as an alias so older code paths keep compiling.
  String get aces => patientId;
  String get mrn => patientId;

  /// Display name. Prefer `preferred_name`; otherwise fall back to
  /// `assessment.demographics.client_name`; otherwise empty string.
  String get fullName {
    final pn = preferredName?.trim();
    if (pn != null && pn.isNotEmpty) return pn;
    final demo = assessment['demographics'];
    if (demo is Map) {
      final raw = demo['client_name']?.toString().trim();
      if (raw != null && raw.isNotEmpty) {
        // Backend sometimes stores "Last, First" — flip if so.
        if (raw.contains(',')) {
          final parts = raw.split(',').map((s) => s.trim()).toList();
          if (parts.length == 2) return '${parts[1]} ${parts[0]}'.trim();
        }
        return raw;
      }
    }
    return '';
  }

  String get firstName {
    final parts = fullName.split(RegExp(r'\s+'));
    return parts.isEmpty ? '' : parts.first;
  }

  String get lastName {
    final parts = fullName.split(RegExp(r'\s+'));
    return parts.length < 2 ? '' : parts.sublist(1).join(' ');
  }

  String get initials {
    final f = firstName.isNotEmpty ? firstName[0] : '';
    final l = lastName.isNotEmpty ? lastName[0] : '';
    final ini = (f + l).toUpperCase();
    if (ini.isNotEmpty) return ini;
    // No name yet — show last 2 chars of patient_id so the avatar isn't blank.
    return patientId.substring(patientId.length - 2.clamp(0, patientId.length));
  }

  /// Date of birth pulled from `assessment.demographics.dob`. Backend
  /// stores it as a slash-formatted US date ("5/9/1965"). We do best-effort
  /// parsing; returns DateTime(1900) if missing/invalid so age math is
  /// safe but visibly off.
  DateTime get dateOfBirth {
    final demo = assessment['demographics'];
    if (demo is Map) {
      final raw = demo['dob']?.toString().trim();
      if (raw != null && raw.isNotEmpty) {
        final iso = DateTime.tryParse(raw);
        if (iso != null) return iso;
        final m = RegExp('^(\\d{1,2})/(\\d{1,2})/(\\d{4})\$').firstMatch(raw);
        if (m != null) {
          return DateTime(
            int.parse(m.group(3)!),
            int.parse(m.group(1)!),
            int.parse(m.group(2)!),
          );
        }
      }
    }
    return DateTime(1900);
  }

  int get ageYears {
    final dob = dateOfBirth;
    if (dob.year == 1900) return 0;
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month ||
        (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age;
  }

  String get primaryLanguage {
    final demo = assessment['demographics'];
    if (demo is Map) {
      final raw = demo['language']?.toString().trim();
      if (raw != null && raw.isNotEmpty) return raw;
    }
    return 'English';
  }

  String? get providerName {
    final demo = assessment['demographics'];
    if (demo is Map) {
      final raw = demo['facility']?.toString().trim();
      if (raw != null && raw.isNotEmpty) return raw;
    }
    return facilityId;
  }

  /// Avatar color derived from a stable hash of `patient_id` so the same
  /// patient always renders in the same accent across sessions.
  Color get avatarColor {
    const palette = <Color>[
      Color(0xFF0F766E),
      Color(0xFF7C3AED),
      Color(0xFFDC2626),
      Color(0xFFF59E0B),
      Color(0xFF059669),
      Color(0xFF2563EB),
      Color(0xFFDB2777),
      Color(0xFF14B8A6),
    ];
    final h = patientId.hashCode.abs();
    return palette[h % palette.length];
  }
}

/// A document uploaded for a patient. Stored encrypted in S3 (SSE-KMS);
/// only the opaque key is kept client-side.
class CareDocument {
  final String id;
  final String patientId;
  final String filename;
  final int sizeBytes;
  final String mimeType;
  final String s3Key;
  final DateTime uploadedAt;

  const CareDocument({
    required this.id,
    required this.patientId,
    required this.filename,
    required this.sizeBytes,
    required this.mimeType,
    required this.s3Key,
    required this.uploadedAt,
  });
}

/// A voice recording captured during intake. Stored encrypted in S3.
class VoiceRecording {
  final String id;
  final String patientId;
  final String filename;
  final Duration duration;
  final String s3Key;
  final DateTime recordedAt;

  /// Optional run id returned by FastAPI's `POST /reassessment`. When set,
  /// the UI can poll `/patient/{id}/status` to track pipeline progress.
  final String? runId;

  const VoiceRecording({
    required this.id,
    required this.patientId,
    required this.filename,
    required this.duration,
    required this.s3Key,
    required this.recordedAt,
    this.runId,
  });
}
