import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/patient.dart';

/// Single responsibility: get bytes into S3, encrypted (SSE-KMS).
///
/// Pipeline:
///   1. POST /uploads/s3-presign  ->  {upload_url, s3_key}
///   2. PUT bytes to upload_url with `x-amz-server-side-encryption: aws:kms`
///
/// Transcription is NOT triggered from the client. A separate Lambda
/// listens for S3 ObjectCreated events under `patients/.../audio/` and
/// runs Amazon Transcribe Medical asynchronously.
class S3Service {
  S3Service._();
  static final S3Service instance = S3Service._();

  static const _jsonHeaders = {'Content-Type': 'application/json'};

  Uri _uri(String path) => Uri.parse('${AppConfig.backendBaseUrl}$path');

  /* ------------------------------------------------------------------ */
  /*   GENERIC PRESIGN + PUT                                            */
  /* ------------------------------------------------------------------ */

  /// Returns the s3Key the bytes were written to.
  /// `kind` matches the patient prefix segment: `audio`, `documents`,
  /// `care-plans`, `transcripts`, etc.
  Future<String> _presignAndPut({
    required String patientId,
    required String kind,
    required String filename,
    required String contentType,
    required Uint8List bytes,
    void Function(double progress)? onProgress,
  }) async {
    if (patientId.trim().isEmpty) {
      throw S3Exception(
          'patient_id was empty when calling /uploads/s3-presign. '
          'The recorder was opened without a selected patient.');
    }
    final body = {
      'patient_id': patientId,
      'kind': kind,
      'file_name': filename,
      'content_type': contentType,
    };
    dev.log('[S3] POST presign body=$body', name: 'S3Service');
    final presignRes = await http.post(
      _uri(AppConfig.s3PresignPath),
      headers: _jsonHeaders,
      body: jsonEncode(body),
    );
    if (presignRes.statusCode != 200) {
      throw S3Exception(
          'presign failed (${presignRes.statusCode}): ${presignRes.body}');
    }
    final presign = jsonDecode(presignRes.body) as Map<String, dynamic>;
    final uploadUrl = presign['upload_url'] as String;
    final s3Key = presign['s3_key'] as String;

    // Build the PUT headers. S3 verifies the signature against EVERY signed
    // header, so we trust what the Lambda hands back in `required_headers`
    // and fall back to a sane minimum only if the field is missing.
    final required = (presign['required_headers'] as Map?)?.cast<String, dynamic>();
    final putHeaders = <String, String>{
      'Content-Type': contentType,
      'x-amz-server-side-encryption': 'aws:kms',
    };
    if (required != null) {
      required.forEach((k, v) => putHeaders[k] = v.toString());
    }

    final putRes = await http.put(
      Uri.parse(uploadUrl),
      headers: putHeaders,
      body: bytes,
    );
    onProgress?.call(1.0);
    if (putRes.statusCode != 200) {
      throw S3Exception(
          'S3 PUT failed (${putRes.statusCode}): ${putRes.body}');
    }
    _log('PUT', '$kind/$filename', bytes.length);
    return s3Key;
  }

  /* ------------------------------------------------------------------ */
  /*   PUBLIC API                                                       */
  /* ------------------------------------------------------------------ */

  Future<CareDocument> uploadDocument({
    required String patientId,
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    if (!AppConfig.backendEnabled) {
      return _stubDocument(patientId, filename, bytes.length, mimeType);
    }
    final s3Key = await _presignAndPut(
      patientId: patientId,
      kind: 'documents',
      filename: filename,
      contentType: mimeType,
      bytes: bytes,
    );
    return CareDocument(
      id: _id(),
      patientId: patientId,
      filename: filename,
      sizeBytes: bytes.length,
      mimeType: mimeType,
      s3Key: s3Key,
      uploadedAt: DateTime.now(),
    );
  }

  /// Upload a finished recording. Audio lands directly in the committed
  /// `patients/<id>/audio/` prefix — no staging step. Transcription happens
  /// server-side asynchronously.
  Future<VoiceRecording> uploadAudio({
    required String patientId,
    required String filename,
    required Uint8List bytes,
    required Duration duration,
    String contentType = 'audio/m4a',
  }) async {
    if (!AppConfig.backendEnabled) {
      return _stubRecording(patientId, filename, duration);
    }
    final s3Key = await _presignAndPut(
      patientId: patientId,
      kind: 'audio',
      filename: filename,
      contentType: contentType,
      bytes: bytes,
    );
    return VoiceRecording(
      id: _id(),
      patientId: patientId,
      filename: filename,
      duration: duration,
      s3Key: s3Key,
      recordedAt: DateTime.now(),
    );
  }

  Future<String> uploadCarePlanPdf({
    required String patientId,
    required String filename,
    required Uint8List bytes,
  }) async {
    if (!AppConfig.backendEnabled) {
      _log('care-plan PDF (stub)',
          'patients/$patientId/care-plans/$filename', bytes.length);
      return 'patients/$patientId/care-plans/${_id()}-$filename';
    }
    return _presignAndPut(
      patientId: patientId,
      kind: 'care-plans',
      filename: filename,
      contentType: 'application/pdf',
      bytes: bytes,
    );
  }

  String presignedUrl(String s3Key) {
    if (AppConfig.s3BucketUrl.isEmpty) return 'stub://local-preview/$s3Key';
    return '${AppConfig.s3BucketUrl}/$s3Key';
  }

  /* ------------------------------------------------------------------ */
  /*   STUB FALLBACKS (when backendBaseUrl is empty)                    */
  /* ------------------------------------------------------------------ */

  CareDocument _stubDocument(
      String patientId, String filename, int size, String mime) {
    final id = _id();
    final key = 'patients/$patientId/documents/$id-$filename';
    _log('PutObject(doc) (stub)', key, size);
    return CareDocument(
      id: id,
      patientId: patientId,
      filename: filename,
      sizeBytes: size,
      mimeType: mime,
      s3Key: key,
      uploadedAt: DateTime.now(),
    );
  }

  VoiceRecording _stubRecording(
      String patientId, String filename, Duration duration) {
    final id = _id();
    final key = 'patients/$patientId/audio/$id-$filename';
    _log('PutObject(audio) (stub)', key, null);
    return VoiceRecording(
      id: id,
      patientId: patientId,
      filename: filename,
      duration: duration,
      s3Key: key,
      recordedAt: DateTime.now(),
    );
  }

  String _id() =>
      'obj_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  void _log(String op, String target, int? size) {
    final s = size == null ? '' : ' (${size}B)';
    dev.log('[S3] $op -> $target$s', name: 'S3Service');
  }
}

class S3Exception implements Exception {
  final String message;
  S3Exception(this.message);
  @override
  String toString() => 'S3Exception: $message';
}
