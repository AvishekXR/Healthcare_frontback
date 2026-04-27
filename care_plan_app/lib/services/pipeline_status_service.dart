import 'dart:async';
import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import 'backend_api.dart';

/// Poll `GET /patient/{patient_id}/status` with the cadence recommended
/// in `docs/Flutter_Latency_Guide.md`:
///
///     0–30s elapsed   → every  3 s
///    30–120s elapsed  → every  5 s
///   120–300s elapsed  → every 10 s
///        > 300s       → stop, surface "taking longer than expected"
///
/// Stops automatically once the run reaches `complete | failed |
/// waiting_review`, or when [stop] is called, or after the cap.
class PipelineStatusPoller extends ChangeNotifier {
  PipelineStatusPoller._();
  static final PipelineStatusPoller instance = PipelineStatusPoller._();

  Timer? _timer;
  Stopwatch? _watch;
  String? _patientId;
  PipelineStatus? _last;
  bool _giveUp = false;

  PipelineStatus? get latest => _last;
  bool get isRunning => _timer != null;
  bool get gaveUp => _giveUp;
  String? get patientId => _patientId;

  void start(String patientId) {
    if (!AppConfig.apiEnabled) return;
    if (_patientId == patientId && _timer != null) return;
    stop();
    _patientId = patientId;
    _watch = Stopwatch()..start();
    _giveUp = false;
    _scheduleNext();
    notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _watch = null;
    notifyListeners();
  }

  Duration _interval(Duration elapsed) {
    if (elapsed.inSeconds < 30) return const Duration(seconds: 3);
    if (elapsed.inSeconds < 120) return const Duration(seconds: 5);
    return const Duration(seconds: 10);
  }

  void _scheduleNext() {
    if (_patientId == null || _watch == null) return;
    final elapsed = _watch!.elapsed;
    if (elapsed.inSeconds > 300) {
      _giveUp = true;
      stop();
      return;
    }
    _timer = Timer(_interval(elapsed), _tick);
  }

  Future<void> _tick() async {
    final pid = _patientId;
    if (pid == null) return;
    try {
      final json = await BackendApi.instance.get('/patient/$pid/status');
      _last = PipelineStatus.fromJson(json);
      notifyListeners();
      if (_last!.isTerminal) {
        stop();
        return;
      }
    } on BackendException catch (e) {
      dev.log('status poll error: $e', name: 'PipelineStatusPoller');
    } catch (e) {
      dev.log('status poll error: $e', name: 'PipelineStatusPoller');
    }
    _scheduleNext();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

class PipelineStatus {
  final String patientId;
  final String? runId;

  /// One of: none | queued | running | waiting_review | complete | failed.
  final String status;

  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? error;
  final bool hasPendingReview;

  const PipelineStatus({
    required this.patientId,
    required this.status,
    this.runId,
    this.startedAt,
    this.completedAt,
    this.error,
    this.hasPendingReview = false,
  });

  bool get isTerminal =>
      status == 'complete' ||
      status == 'failed' ||
      status == 'waiting_review';

  factory PipelineStatus.fromJson(Map<String, dynamic> json) {
    return PipelineStatus(
      patientId: (json['patient_id'] ?? '').toString(),
      runId: json['run_id'] as String?,
      status: (json['status'] ?? 'none').toString(),
      startedAt: DateTime.tryParse(json['started_at']?.toString() ?? ''),
      completedAt:
          DateTime.tryParse(json['completed_at']?.toString() ?? ''),
      error: json['error'] as String?,
      hasPendingReview:
          (json['has_pending_review'] as bool?) ?? false,
    );
  }
}
