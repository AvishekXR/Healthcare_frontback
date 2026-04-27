import 'dart:async';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/patient.dart';
import 'backend_api.dart';

/// Singleton patient store.
///
/// Two modes:
///   * **Live** (when `BACKEND_API_URL` is set in `.env`):
///       - `refresh()` calls `GET /patients` and replaces the cache.
///       - `add()`     calls `POST /patients`.
///       - `update()`  calls `PATCH /patients/{patient_id}`.
///       - `byId()`    fetches `GET /patients/{patient_id}` on demand.
///       - `remove()`  is **not supported** — backend forbids hard deletes
///         (HIPAA). The method becomes a no-op + logged warning.
///   * **Stub** (no `BACKEND_API_URL`): pure in-memory list, no seed data
///     to keep the UI honest about "you must create patients yourself".
///
/// Documents and recordings the user adds locally are kept in memory and
/// piggy-back on the cached `Patient` instance — they're not part of the
/// FastAPI contract.
class PatientRepository extends ChangeNotifier {
  PatientRepository._();
  static final PatientRepository instance = PatientRepository._();

  final List<Patient> _patients = [];
  bool _loaded = false;
  bool _loading = false;
  String? _lastError;

  bool get isLive => AppConfig.apiEnabled;
  bool get isLoaded => _loaded;
  bool get isLoading => _loading;
  String? get lastError => _lastError;

  List<Patient> get all => List.unmodifiable(_patients);

  Patient? byId(String id) {
    for (final p in _patients) {
      if (p.patientId == id) return p;
    }
    return null;
  }

  /// Case-insensitive search across name + ACES id + language.
  List<Patient> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return _patients.where((p) {
      return p.fullName.toLowerCase().contains(q) ||
          p.patientId.toLowerCase().contains(q) ||
          p.primaryLanguage.toLowerCase().contains(q);
    }).toList();
  }

  /* ---------------- Backend-backed ops ---------------- */

  /// Pull the full list from FastAPI. In stub mode this is a no-op.
  Future<void> refresh({bool force = false}) async {
    if (_loading) return;
    if (!isLive) {
      _loaded = true;
      notifyListeners();
      return;
    }
    if (_loaded && !force) return;

    _loading = true;
    _lastError = null;
    notifyListeners();
    try {
      final res = await BackendApi.instance.get('/patients');
      final items = (res['items'] as List?) ?? const [];
      _patients
        ..clear()
        ..addAll(items
            .whereType<Map<String, dynamic>>()
            .map(Patient.fromJson));
      _loaded = true;
    } on BackendException catch (e) {
      _lastError = e.message;
      dev.log('refresh failed: $e', name: 'PatientRepository');
    } catch (e) {
      _lastError = e.toString();
      dev.log('refresh failed: $e', name: 'PatientRepository');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Fetch a single patient (full assessment) and merge into the cache.
  Future<Patient?> fetch(String patientId) async {
    if (!isLive) return byId(patientId);
    try {
      final json = await BackendApi.instance.get('/patients/$patientId');
      final fresh = Patient.fromJson(json);
      _replaceOrInsert(fresh);
      notifyListeners();
      return byId(patientId);
    } on BackendException catch (e) {
      _lastError = e.message;
      dev.log('fetch($patientId) failed: $e', name: 'PatientRepository');
      return null;
    }
  }

  /// Create a patient. Returns the persisted record on success.
  /// Throws `BackendException` on backend errors so the caller can render
  /// validation messages (409 already-exists, 422 bad ACES, etc).
  Future<Patient> add(Patient draft) async {
    if (!isLive) {
      _patients.insert(0, draft);
      notifyListeners();
      return draft;
    }
    final body = draft.toCreateBody();
    final json = await BackendApi.instance.post('/patients', body: body);
    final created = Patient.fromJson(json);
    _replaceOrInsert(created);
    notifyListeners();
    return created;
  }

  /// PATCH a patient. `assessmentPatch` is a flat `{ "dotted.path": value }`.
  Future<Patient?> update(
    String patientId, {
    String? preferredName,
    String? facilityId,
    Map<String, dynamic>? assessmentPatch,
  }) async {
    final body = <String, dynamic>{
      if (preferredName != null) 'preferred_name': preferredName,
      if (facilityId != null) 'facility_id': facilityId,
      if (assessmentPatch != null && assessmentPatch.isNotEmpty)
        'assessment_patch': assessmentPatch,
    };
    if (body.isEmpty) return byId(patientId);

    if (!isLive) {
      // Apply locally so demo mode behaves the same.
      final existing = byId(patientId);
      if (existing == null) return null;
      final patched = existing.copyWith(
        preferredName: preferredName,
        facilityId: facilityId,
      );
      _replaceOrInsert(patched);
      notifyListeners();
      return patched;
    }

    final json =
        await BackendApi.instance.patch('/patients/$patientId', body: body);
    final updated = Patient.fromJson(json);
    _replaceOrInsert(updated);
    notifyListeners();
    return updated;
  }

  /// Backend forbids hard deletes (HIPAA). Method retained for UI parity
  /// but is a no-op + warning in live mode.
  void remove(String id) {
    if (isLive) {
      dev.log(
        'remove($id) ignored — FastAPI does not expose DELETE /patients (HIPAA soft-archive only).',
        name: 'PatientRepository',
      );
      return;
    }
    final initial = _patients.length;
    _patients.removeWhere((p) => p.patientId == id);
    if (_patients.length != initial) notifyListeners();
  }

  /* ---------------- Local-only document/recording bookkeeping ---------------- */

  void addDocument(String patientId, CareDocument doc) {
    final p = byId(patientId);
    if (p == null) return;
    p.documents.insert(0, doc);
    notifyListeners();
  }

  void addRecording(String patientId, VoiceRecording rec) {
    final p = byId(patientId);
    if (p == null) return;
    p.recordings.insert(0, rec);
    notifyListeners();
  }

  /* ---------------- Helpers ---------------- */

  void _replaceOrInsert(Patient p) {
    final idx = _patients.indexWhere((e) => e.patientId == p.patientId);
    if (idx >= 0) {
      // Preserve client-side documents/recordings the user added locally.
      final preserved = _patients[idx];
      _patients[idx] = p.copyWith(
        documents: preserved.documents,
        recordings: preserved.recordings,
      );
    } else {
      _patients.insert(0, p);
    }
  }

  /// Used by AddPatientScreen when generating a fallback ACES id during
  /// dev mode. Always returns a 9-digit numeric string per the backend
  /// `^\d{9}$` constraint.
  String nextStubAcesId() {
    final ms = DateTime.now().millisecondsSinceEpoch.toString();
    return ms.substring(ms.length - 9).padLeft(9, '0');
  }
}
