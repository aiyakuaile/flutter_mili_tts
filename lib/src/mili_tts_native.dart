// Native implementation: the Rust engine runs in a dedicated worker
// isolate that owns the native handle; only paths, text, PCM and
// timings cross the isolate boundary, so synthesis never blocks the UI.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'bindings.dart';
import 'mili_tts_common.dart';

DynamicLibrary _openLibrary() {
  if (Platform.isAndroid || Platform.isLinux) {
    return DynamicLibrary.open('libmili_tts.so');
  }
  if (Platform.isWindows) {
    return DynamicLibrary.open('mili_tts.dll');
  }
  // iOS/macOS: vendored dynamic framework; process lookup first,
  // then the framework bundle path.
  try {
    final process = DynamicLibrary.process();
    process.lookup('chibi_tts_create_mandarin');
    return process;
  } catch (_) {
    return DynamicLibrary.open('MiliTts.framework/MiliTts');
  }
}

/// A loaded mili-tts voice. Create with [MiliTts.open], release with
/// [close]. One instance = one voice model file; switching voices means
/// opening another instance (the model is only ~5 MB).
class MiliTts {
  MiliTts._(this._voiceModelPath, this._yomiModelPath);

  final String _voiceModelPath;
  final String? _yomiModelPath;

  Isolate? _worker;
  ReceivePort? _receivePort;
  SendPort? _workerPort;
  Completer<void>? _workerReady;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = {};
  bool _closed = false;

  /// Voice ids contained in the loaded model (e.g. ['suqing']).
  List<String> voices = const [];

  /// Output sample rate (24000).
  int sampleRate = 24000;

  static String get version => miliTtsVersion;

  /// Loads [voiceModelPath] (a mili-tts-zh-*-q8_0.gguf file) and,
  /// when given, the mili-yomi-zh polyphone model. Without the yomi
  /// model the frontend reads polyphones by rule only.
  static Future<MiliTts> open({
    required String voiceModelPath,
    String? yomiModelPath,
  }) async {
    final tts = MiliTts._(voiceModelPath, yomiModelPath);
    await tts._ensureWorker();
    return tts;
  }

  /// Web-only entry point; on native platforms use [open] with paths.
  static Future<MiliTts> openWeb({
    required Uint8List voiceModelBytes,
    Uint8List? yomiModelBytes,
    String? engineBaseUrl,
  }) =>
      throw UnsupportedError(
          'MiliTts.openWeb is web-only; use MiliTts.open with file paths');

  Future<void> _ensureWorker() async {
    if (_workerPort != null) return;
    if (_workerReady != null) return _workerReady!.future;
    final ready = Completer<void>();
    _workerReady = ready;
    final receive = ReceivePort();
    _receivePort = receive;
    receive.listen((message) {
      if (message is SendPort) {
        _workerPort = message;
        message.send({
          'cmd': 'open',
          'voice': _voiceModelPath,
          'yomi': _yomiModelPath,
        });
      } else if (message is Map) {
        final id = message['id'] as int?;
        if (id == null) {
          // open handshake reply
          if (message['error'] != null) {
            if (!ready.isCompleted) {
              ready.completeError(MiliTtsException('${message['error']}'));
            }
          } else {
            voices = (message['voices'] as List).cast<String>();
            sampleRate = message['sampleRate'] as int;
            if (!ready.isCompleted) ready.complete();
          }
        } else {
          final completer = _pending.remove(id);
          if (completer == null) return;
          if (message['error'] != null) {
            completer.completeError(MiliTtsException('${message['error']}'));
          } else {
            completer.complete(message['result']);
          }
        }
      }
    });
    _worker = await Isolate.spawn(_workerMain, receive.sendPort);
    try {
      await ready.future;
    } catch (_) {
      _worker?.kill(priority: Isolate.immediate);
      _worker = null;
      _workerPort = null;
      _workerReady = null;
      _receivePort?.close();
      _receivePort = null;
      rethrow;
    }
  }

  /// Synthesizes [text] (Mandarin; numbers/dates/currency are read
  /// aloud by the frontend). [speed] 1.0 is normal, [pitchShift] is in
  /// semitones-ish units accepted by the engine, [seed] fixes the
  /// stochastic vocoder noise.
  Future<MiliSynthesis> synthesize(
    String text, {
    double speed = 1.0,
    double pitchShift = 0.0,
    int seed = 42,
  }) async {
    if (_closed) throw MiliTtsException('MiliTts is closed');
    await _ensureWorker();
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _workerPort!.send({
      'cmd': 'synthesize',
      'id': id,
      'text': text,
      'speed': speed,
      'pitchShift': pitchShift,
      'seed': seed,
    });
    final result = await completer.future as Map;
    final wav = result['wav'] as Uint8List;
    final words = (result['words'] as List)
        .map((w) => MiliWordTiming(
              utf16Start: w['utf16Start'] as int,
              utf16End: w['utf16End'] as int,
              startMs: w['startMs'] as int,
              endMs: w['endMs'] as int,
              text: w['text'] as String,
            ))
        .toList();
    return MiliSynthesis(
      pcm: _wavToPcm(wav),
      sampleRate: sampleRate,
      wavBytes: wav,
      words: words,
    );
  }

  /// Cancels any in-flight synthesis by restarting the worker isolate.
  /// The model reloads lazily on the next [synthesize] call.
  Future<void> cancelCurrent() async {
    _worker?.kill(priority: Isolate.immediate);
    _worker = null;
    _workerPort = null;
    _workerReady = null;
    _receivePort?.close();
    _receivePort = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(MiliTtsException('cancelled'));
    }
    _pending.clear();
  }

  Future<void> close() async {
    _closed = true;
    await cancelCurrent();
  }
}

Float32List _wavToPcm(Uint8List wav) {
  // Engine returns canonical 44-byte-header PCM16 mono WAV.
  final data = ByteData.sublistView(wav);
  var offset = 12;
  while (offset + 8 <= wav.length) {
    final chunk = String.fromCharCodes(wav.sublist(offset, offset + 4));
    final size = data.getUint32(offset + 4, Endian.little);
    if (chunk == 'data') {
      final count = size ~/ 2;
      final pcm = Float32List(count);
      for (var i = 0; i < count; i++) {
        pcm[i] = data.getInt16(offset + 8 + i * 2, Endian.little) / 32768.0;
      }
      return pcm;
    }
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw MiliTtsException('engine WAV has no data chunk');
}

void _workerMain(SendPort mainPort) {
  final receive = ReceivePort();
  mainPort.send(receive.sendPort);
  MiliBindings? bindings;
  Pointer<ChibiTtsHandle>? handle;

  String takeError(Pointer<Pointer<Utf8>> errOut) {
    final ptr = errOut.value;
    if (ptr == nullptr) return 'unknown engine error';
    final message = ptr.toDartString();
    bindings!.freeString(ptr);
    return message;
  }

  receive.listen((message) {
    final map = message as Map;
    switch (map['cmd']) {
      case 'open':
        try {
          bindings = MiliBindings(_openLibrary());
          final voicePath = (map['voice'] as String).toNativeUtf8();
          final yomi = map['yomi'] as String?;
          final yomiPath =
              yomi == null ? nullptr.cast<Utf8>() : yomi.toNativeUtf8();
          final errOut = calloc<Pointer<Utf8>>();
          handle = bindings!.createMandarin(voicePath, yomiPath, errOut);
          calloc.free(voicePath);
          if (yomi != null) calloc.free(yomiPath);
          if (handle == nullptr) {
            final error = takeError(errOut);
            calloc.free(errOut);
            mainPort.send({'error': error});
            return;
          }
          calloc.free(errOut);
          final csvPtr = bindings!.voicesCsv(handle!);
          final csv = csvPtr == nullptr ? '' : csvPtr.toDartString();
          if (csvPtr != nullptr) bindings!.freeString(csvPtr);
          mainPort.send({
            'voices': csv.isEmpty ? <String>[] : csv.split(','),
            'sampleRate': bindings!.sampleRate(handle!),
          });
        } catch (e) {
          mainPort.send({'error': '$e'});
        }
      case 'synthesize':
        final id = map['id'] as int;
        try {
          if (handle == null || handle == nullptr) {
            throw MiliTtsException('engine not open');
          }
          final text = (map['text'] as String).toNativeUtf8();
          final outBuf = calloc<Pointer<Uint8>>();
          final outLen = calloc<Size>();
          final outTimings = calloc<Pointer<Utf8>>();
          final errOut = calloc<Pointer<Utf8>>();
          final rc = bindings!.synthesizeWithTimestamps(
            handle!,
            text,
            nullptr.cast<Utf8>(),
            (map['speed'] as num).toDouble(),
            (map['pitchShift'] as num).toDouble(),
            map['seed'] as int,
            outBuf,
            outLen,
            outTimings,
            errOut,
          );
          calloc.free(text);
          if (rc != 0) {
            final error = takeError(errOut);
            calloc.free(outBuf);
            calloc.free(outLen);
            calloc.free(outTimings);
            calloc.free(errOut);
            mainPort.send({'id': id, 'error': 'synthesis failed ($rc): $error'});
            return;
          }
          final wav = Uint8List.fromList(
              outBuf.value.asTypedList(outLen.value));
          bindings!.freeBuffer(outBuf.value, outLen.value);
          var words = <Map<String, Object?>>[];
          if (outTimings.value != nullptr) {
            final json = outTimings.value.toDartString();
            bindings!.freeString(outTimings.value);
            words = (jsonDecode(json) as List)
                .map((w) => <String, Object?>{
                      'utf16Start': (w['utf16_start'] as num).toInt(),
                      'utf16End': (w['utf16_end'] as num).toInt(),
                      'startMs': (w['start_ms'] as num).toInt(),
                      'endMs': (w['end_ms'] as num).toInt(),
                      'text': w['text'] as String,
                    })
                .toList();
          }
          calloc.free(outBuf);
          calloc.free(outLen);
          calloc.free(outTimings);
          calloc.free(errOut);
          mainPort.send({
            'id': id,
            'result': {'wav': wav, 'words': words},
          });
        } catch (e) {
          mainPort.send({'id': id, 'error': '$e'});
        }
    }
  });
}
