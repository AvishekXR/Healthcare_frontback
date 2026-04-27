import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:record/record.dart';

import '../config/app_config.dart';
import '../models/patient.dart';
import '../services/audio_recorder_service.dart';
import '../services/backend_api.dart';
import '../services/patient_repository.dart';
import '../services/pipeline_status_service.dart';
import '../services/s3_service.dart';

const _brand = Color(0xFF0F766E);
const _brandDark = Color(0xFF115E59);
const _ink = Color(0xFF0F172A);
const _sub = Color(0xFF64748B);
const _surface = Color(0xFFF8FAFC);
const _line = Color(0xFFE2E8F0);
const _danger = Color(0xFFDC2626);

enum _Phase { idle, recording, uploading, done, error }

class VoiceRecordingScreen extends StatefulWidget {
  final Patient patient;
  const VoiceRecordingScreen({super.key, required this.patient});

  @override
  State<VoiceRecordingScreen> createState() => _VoiceRecordingScreenState();
}

class _VoiceRecordingScreenState extends State<VoiceRecordingScreen>
    with TickerProviderStateMixin {
  final _recorder = AudioRecorderService();
  final _s3 = S3Service.instance;

  _Phase _phase = _Phase.idle;
  String? _errorMessage;
  String? _uploadedKey;
  String? _runId;
  double _uploadProgress = 0.0;

  // Decoupled UI state — these tick frequently while recording and would
  // cause whole-screen rebuilds if held in `setState`. Bound only to the
  // widgets that visualise them (timer text, waveform).
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);
  final ValueNotifier<List<double>> _amps =
      ValueNotifier(<double>[for (int i = 0; i < 40; i++) 0.0]);

  Timer? _ticker;
  StreamSubscription<Amplitude>? _ampSub;
  late final AnimationController _pulse;
  DateTime? _recordStartedAt;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    // Start recording immediately when the screen opens.
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ampSub?.cancel();
    _pulse.dispose();
    _recorder.dispose();
    _elapsed.dispose();
    _amps.dispose();
    super.dispose();
  }

  Future<void> _begin() async {
    try {
      await _recorder.start();
      _recordStartedAt = DateTime.now();
      setState(() => _phase = _Phase.recording);
      // 200ms tick is enough granularity for an mm:ss display and avoids
      // a setState storm at higher frequencies.
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted || _recordStartedAt == null) return;
        _elapsed.value = DateTime.now().difference(_recordStartedAt!);
      });
      _ampSub = _recorder.amplitudeStream.listen(_onAmplitude);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _errorMessage = e.toString();
      });
    }
  }

  void _onAmplitude(Amplitude amp) {
    // amp.current is in dBFS, typically -160 (silent) to 0 (max).
    final db = amp.current.isFinite ? amp.current : -60.0;
    final normalized = ((db + 60) / 60).clamp(0.0, 1.0);
    // Build a brand-new list and assign to the notifier — only the
    // ValueListenableBuilder for the waveform rebuilds. The timer, status
    // banner, action buttons etc. stay put. This is what eliminates the
    // 5-second cumulative lag on web.
    final next = List<double>.from(_amps.value)..add(normalized.toDouble());
    while (next.length > 40) {
      next.removeAt(0);
    }
    _amps.value = next;
  }

  Future<void> _stopAndSave() async {
    if (_phase != _Phase.recording) return;
    _ticker?.cancel();
    _ampSub?.cancel();
    setState(() {
      _phase = _Phase.uploading;
      _uploadProgress = 0.05;
    });

    try {
      final result = await _recorder.stop();
      setState(() => _uploadProgress = 0.3);

      final filename =
          'voice-${DateTime.now().millisecondsSinceEpoch}.${_recorder.fileExtension}';
      final rec = await _s3.uploadAudio(
        patientId: widget.patient.id,
        filename: filename,
        bytes: result.bytes,
        duration: result.duration,
        contentType: _recorder.contentType,
      );
      setState(() => _uploadProgress = 0.75);

      // After the audio file is safely in S3, kick the FastAPI
      // reassessment pipeline so the worker picks up Transcribe Medical
      // → Bedrock Claude. Best-effort: if FastAPI isn't configured we
      // still keep the Lambda-uploaded audio. If it errors we surface
      // the message but don't roll the upload back.
      String? runId;
      String? backendNote;
      if (AppConfig.apiEnabled) {
        try {
          final res = await BackendApi.instance.post(
            '/reassessment',
            body: {
              'patient_id': widget.patient.id,
              'audio_s3_key': rec.s3Key,
            },
          );
          runId = res['run_id'] as String?;
        } on BackendException catch (e) {
          backendNote = 'Audio saved, but pipeline trigger failed: ${e.message}';
        } catch (e) {
          backendNote = 'Audio saved, but pipeline trigger failed: $e';
        }
      }

      _runId = runId;
      PatientRepository.instance.addRecording(
        widget.patient.id,
        VoiceRecording(
          id: rec.id,
          patientId: rec.patientId,
          filename: rec.filename,
          duration: rec.duration,
          s3Key: rec.s3Key,
          recordedAt: rec.recordedAt,
          runId: runId,
        ),
      );

      // Kick the pipeline status poller so the patient screen / dashboard
      // can show "queued → running → complete" without bespoke wiring per
      // screen. Caps out automatically per the Latency Guide cadence.
      if (_runId != null) {
        PipelineStatusPoller.instance.start(widget.patient.id);
      }

      if (!mounted) return;
      setState(() {
        _phase = _Phase.done;
        _uploadProgress = 1.0;
        _uploadedKey = rec.s3Key;
        if (backendNote != null) _errorMessage = backendNote;
      });
      // Auto-dismiss after a brief success moment.
      Future.delayed(const Duration(milliseconds: 1100), () {
        if (mounted) Navigator.of(context).pop(true);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _cancel() async {
    if (_phase == _Phase.uploading) return; // cannot cancel mid-upload
    if (_phase == _Phase.recording) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Discard recording?'),
          content: const Text(
              'Going back will throw away the audio. Nothing will be uploaded.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Stay')),
            ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: _danger),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard',
                    style: TextStyle(color: Colors.white))),
          ],
        ),
      );
      if (ok != true) return;
    }
    await _recorder.cancel();
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase == _Phase.idle || _phase == _Phase.done,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await _cancel();
      },
      child: Scaffold(
        backgroundColor: _surface,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    _topBar(),
                    const SizedBox(height: 32),
                    Expanded(child: _stage()),
                    const SizedBox(height: 24),
                    _actions(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _cancel,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.patient.fullName,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
              Text(
                  'ACES ${widget.patient.aces} · Age ${widget.patient.ageYears}',
                  style: const TextStyle(fontSize: 11, color: _sub)),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: _line),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.shield_moon_rounded, size: 13, color: _brand),
              SizedBox(width: 6),
              Text('SSE-KMS',
                  style: TextStyle(
                      fontSize: 11,
                      color: _brand,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stage() {
    switch (_phase) {
      case _Phase.idle:
      case _Phase.recording:
        return _recordingStage();
      case _Phase.uploading:
        return _uploadingStage();
      case _Phase.done:
        return _doneStage();
      case _Phase.error:
        return _errorStage();
    }
  }

  Widget _recordingStage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _MicHalo(controller: _pulse, active: _phase == _Phase.recording),
        const SizedBox(height: 32),
        ValueListenableBuilder<Duration>(
          valueListenable: _elapsed,
          builder: (_, value, __) => Text(
            _fmt(value),
            style: const TextStyle(
                fontSize: 56,
                fontWeight: FontWeight.w800,
                color: _ink,
                letterSpacing: -1.5,
                fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
        const SizedBox(height: 8),
        Text(_phase == _Phase.recording ? 'Recording…' : 'Starting microphone…',
            style: const TextStyle(
                fontSize: 13,
                color: _sub,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4)),
        const SizedBox(height: 36),
        SizedBox(
          height: 56,
          child: ValueListenableBuilder<List<double>>(
            valueListenable: _amps,
            builder: (_, value, __) => _Waveform(amps: value),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Audio is held locally until you tap Stop & Save.\nNothing is sent to S3 yet.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: _sub, height: 1.5),
        ),
      ],
    );
  }

  Widget _uploadingStage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 80,
          height: 80,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 80,
                height: 80,
                child: CircularProgressIndicator(
                  value: _uploadProgress > 0.05 ? _uploadProgress : null,
                  strokeWidth: 5,
                  color: _brand,
                  backgroundColor: _brand.withValues(alpha: 0.15),
                ),
              ),
              const Icon(Icons.cloud_upload_outlined,
                  color: _brand, size: 36),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Encrypting & uploading to S3…',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _ink)),
        const SizedBox(height: 6),
        Text(
          '${(_uploadProgress * 100).toStringAsFixed(0)}% · ${_fmt(_elapsed.value)} of audio',
          style: const TextStyle(fontSize: 12, color: _sub),
        ),
      ],
    );
  }

  Widget _doneStage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOutBack,
          builder: (_, t, __) => Transform.scale(
            scale: t,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _brand.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, color: _brand, size: 48),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Saved to encrypted S3',
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 6),
        if (_uploadedKey != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(_uploadedKey!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 11, color: _sub, height: 1.5)),
          ),
      ],
    );
  }

  Widget _errorStage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: _danger.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.error_outline_rounded,
              color: _danger, size: 40),
        ),
        const SizedBox(height: 22),
        const Text('Something went wrong',
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(_errorMessage ?? 'Unknown error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 12, color: _sub, height: 1.5)),
        ),
      ],
    );
  }

  Widget _actions() {
    if (_phase == _Phase.recording) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _cancel,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text('Cancel'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _danger,
                side: const BorderSide(color: _danger),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: _stopAndSave,
              icon: const Icon(Icons.stop_circle_rounded, size: 22),
              label: const Text('Stop & Save'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      );
    }
    if (_phase == _Phase.error) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Close'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: () {
                _elapsed.value = Duration.zero;
                _amps.value = <double>[for (int i = 0; i < 40; i++) 0.0];
                setState(() {
                  _phase = _Phase.idle;
                  _errorMessage = null;
                });
                _begin();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _brand,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Retry'),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) return '${d.inHours}:$m:$s';
    return '$m:$s';
  }
}

/* ------------------------- mic halo (pulsing rings) ------------------------- */

class _MicHalo extends StatelessWidget {
  final AnimationController controller;
  final bool active;
  const _MicHalo({required this.controller, required this.active});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      height: 220,
      child: AnimatedBuilder(
        animation: controller,
        builder: (_, __) {
          final t = controller.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              if (active) _ring(t),
              if (active) _ring((t + 0.33) % 1),
              if (active) _ring((t + 0.66) % 1),
              Container(
                width: 124,
                height: 124,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_brand, _brandDark],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _brand.withValues(alpha: 0.45),
                      blurRadius: 30,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: const Icon(Icons.mic_rounded,
                    color: Colors.white, size: 54),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _ring(double t) {
    return Container(
      width: 124 + 96 * t,
      height: 124 + 96 * t,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _brand.withValues(alpha: (1 - t) * 0.22),
      ),
    );
  }
}

/* --------------------------- waveform amplitude bars -------------------------- */

class _Waveform extends StatelessWidget {
  final List<double> amps;
  const _Waveform({required this.amps});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WavePainter(amps),
      size: Size.infinite,
    );
  }
}

class _WavePainter extends CustomPainter {
  final List<double> amps;
  _WavePainter(this.amps);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _brand
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    final n = amps.length;
    final gap = size.width / (n + 1);
    for (int i = 0; i < n; i++) {
      final x = gap * (i + 1);
      final h = math.max(4.0, amps[i] * size.height);
      final y0 = (size.height - h) / 2;
      canvas.drawLine(Offset(x, y0), Offset(x, y0 + h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => true;
}
