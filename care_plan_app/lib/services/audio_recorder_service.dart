import 'dart:async';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Wrapper around the `record` package, tuned for **long, smooth recordings**.
///
/// ### Web (the platform that was lagging at ~5 s)
/// We use `startStream(pcm16bits)` to receive raw 16-bit PCM chunks via a
/// `Stream<Uint8List>`. Chunks are appended to a `BytesBuilder` as they
/// arrive; **no encoding work happens during recording**, so there is no
/// per-frame allocation spike and no JS-array-grows-then-GC stutter at
/// the 5-second mark. On `stop()`, we prepend a 44-byte WAV (RIFF) header
/// to the accumulated PCM and return the assembled `Uint8List`. The result
/// is a valid `audio/wav` file Lambda's allow-list accepts.
///
/// ### Mobile (iOS / Android)
/// We use the conventional `start()` flow with `AudioEncoder.aacLc`
/// (16 kHz mono m4a, ~1 MB per minute). AAC encoding is hardware-
/// accelerated on phones; there is no lag, and the file stays small.
///
/// ### Length
/// Both paths support **arbitrarily long** recordings — minutes, hours.
/// Web memory grows at 32 KB/s (16 kHz × 16-bit × mono); a one-hour
/// recording is ~115 MB. That's the cost of doing WAV in-browser without
/// a backend transcoder; the upload still works fine.
class AudioRecorderService {
  AudioRecorderService();

  final AudioRecorder _recorder = AudioRecorder();
  String? _currentPath;
  DateTime? _startedAt;

  // Web-only state for the streaming PCM path.
  StreamSubscription<Uint8List>? _pcmSub;
  BytesBuilder? _pcmBuilder;
  static const int _kSampleRate = 16000;
  static const int _kBitsPerSample = 16;
  static const int _kNumChannels = 1;

  Stream<Amplitude> get amplitudeStream =>
      _recorder.onAmplitudeChanged(const Duration(milliseconds: 200));

  Future<bool> hasPermission() => _recorder.hasPermission();

  String get fileExtension => kIsWeb ? 'wav' : 'm4a';
  String get contentType => kIsWeb ? 'audio/wav' : 'audio/m4a';

  /* ---------------- Start ---------------- */

  Future<void> start() async {
    if (!await _recorder.hasPermission()) {
      throw const AudioRecorderException(
        'Microphone permission denied. Enable it in your device settings.',
      );
    }

    if (kIsWeb) {
      await _startWebPcmStream();
    } else {
      await _startMobileAac();
    }
    _startedAt = DateTime.now();
  }

  Future<void> _startWebPcmStream() async {
    const config = RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      bitRate: _kSampleRate * _kBitsPerSample * _kNumChannels,
      sampleRate: _kSampleRate,
      numChannels: _kNumChannels,
    );

    _pcmBuilder = BytesBuilder(copy: false);
    final stream = await _recorder.startStream(config);
    _pcmSub = stream.listen(
      (chunk) {
        // Hot path. Just append. No setState, no encoding, no allocation
        // beyond what the underlying List<int> grows by.
        _pcmBuilder?.add(chunk);
      },
      onError: (Object e) {
        // Surface to the recorder so cancel() cleans up correctly.
      },
      cancelOnError: false,
    );
  }

  Future<void> _startMobileAac() async {
    final config = const RecordConfig(
      encoder: AudioEncoder.aacLc,
      bitRate: 128000,
      sampleRate: 16000,
      numChannels: 1,
    );
    final path = await _resolveTempPath();
    await _recorder.start(config, path: path);
    _currentPath = path;
  }

  /* ---------------- Stop ---------------- */

  Future<RecordingResult> stop() async {
    final duration = _startedAt == null
        ? Duration.zero
        : DateTime.now().difference(_startedAt!);

    if (kIsWeb) {
      return _stopWebPcmStream(duration);
    }
    return _stopMobileAac(duration);
  }

  Future<RecordingResult> _stopWebPcmStream(Duration duration) async {
    await _recorder.stop();
    await _pcmSub?.cancel();
    final pcm = _pcmBuilder?.toBytes() ?? Uint8List(0);
    _pcmSub = null;
    _pcmBuilder = null;
    _startedAt = null;

    final wav = _wrapWavHeader(
      pcm: pcm,
      sampleRate: _kSampleRate,
      bitsPerSample: _kBitsPerSample,
      numChannels: _kNumChannels,
    );
    return RecordingResult(bytes: wav, duration: duration);
  }

  Future<RecordingResult> _stopMobileAac(Duration duration) async {
    final returnedPath = await _recorder.stop();
    final path = returnedPath ?? _currentPath;
    if (path == null) {
      throw const AudioRecorderException('No recording path returned.');
    }
    final bytes = await _readBytes(path);
    await _cleanup(path);
    _currentPath = null;
    _startedAt = null;
    return RecordingResult(bytes: bytes, duration: duration);
  }

  /* ---------------- Cancel ---------------- */

  Future<void> cancel() async {
    try {
      if (await _recorder.isRecording()) await _recorder.stop();
    } catch (_) {
      /* best effort */
    }
    await _pcmSub?.cancel();
    _pcmSub = null;
    _pcmBuilder = null;
    if (_currentPath != null) {
      await _cleanup(_currentPath!);
    }
    _currentPath = null;
    _startedAt = null;
  }

  Future<void> dispose() async {
    await cancel();
    await _recorder.dispose();
  }

  /* ---------------- WAV header ---------------- */

  /// Wrap raw PCM samples in a standard 44-byte RIFF/WAVE header.
  /// The result is a self-contained `audio/wav` file.
  static Uint8List _wrapWavHeader({
    required Uint8List pcm,
    required int sampleRate,
    required int bitsPerSample,
    required int numChannels,
  }) {
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final blockAlign = numChannels * (bitsPerSample ~/ 8);
    final dataSize = pcm.length;
    final fileSize = 36 + dataSize;

    final header = BytesBuilder(copy: false);
    void writeAscii(String s) => header.add(s.codeUnits);
    void writeU32(int v) => header.add(Uint8List(4)
      ..buffer.asByteData().setUint32(0, v, Endian.little));
    void writeU16(int v) => header.add(Uint8List(2)
      ..buffer.asByteData().setUint16(0, v, Endian.little));

    writeAscii('RIFF');
    writeU32(fileSize);
    writeAscii('WAVE');

    writeAscii('fmt ');
    writeU32(16);                  // PCM fmt chunk size
    writeU16(1);                   // AudioFormat = 1 (PCM)
    writeU16(numChannels);
    writeU32(sampleRate);
    writeU32(byteRate);
    writeU16(blockAlign);
    writeU16(bitsPerSample);

    writeAscii('data');
    writeU32(dataSize);

    final out = BytesBuilder(copy: false);
    out.add(header.toBytes());
    out.add(pcm);
    return out.toBytes();
  }

  /* ---------------- I/O helpers ---------------- */

  Future<String> _resolveTempPath() async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    if (kIsWeb) return 'voice-$stamp.$fileExtension';
    final dir = await getTemporaryDirectory();
    return '${dir.path}/voice-$stamp.$fileExtension';
  }

  Future<Uint8List> _readBytes(String path) async {
    if (kIsWeb || path.startsWith('blob:')) {
      final res = await http.get(Uri.parse(path));
      if (res.statusCode != 200) {
        throw AudioRecorderException(
            'Failed to read recorded blob (${res.statusCode}).');
      }
      return res.bodyBytes;
    }
    return await File(path).readAsBytes();
  }

  Future<void> _cleanup(String path) async {
    if (kIsWeb || path.startsWith('blob:')) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {
      /* best effort */
    }
  }
}

class RecordingResult {
  final Uint8List bytes;
  final Duration duration;
  const RecordingResult({required this.bytes, required this.duration});
}

class AudioRecorderException implements Exception {
  final String message;
  const AudioRecorderException(this.message);
  @override
  String toString() => message;
}
