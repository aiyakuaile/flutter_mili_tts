// Web implementation: the WASM engine (web/native, built in CI and
// hosted on this repository's GitHub Pages) runs inside a Web Worker
// so synthesis never blocks the page. Model bytes are transferred to
// the worker once at open; PCM + timings come back per synthesis.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'mili_tts_common.dart';

/// Default engine location: this repository's GitHub Pages, versioned
/// directory synced by the release workflow.
String get _defaultEngineBase =>
    'https://aiyakuaile.github.io/flutter_mili_tts/v$miliTtsVersion';

class MiliTts {
  MiliTts._();

  static String get version => miliTtsVersion;

  List<String> voices = const [];
  int sampleRate = 24000;

  web.Worker? _worker;
  int _nextId = 0;
  final Map<int, Completer<Object?>> _pending = {};
  Uint8List? _voiceBytes;
  Uint8List? _yomiBytes;
  String _engineBase = _defaultEngineBase;
  bool _closed = false;

  /// Native-only entry point; on web use [openWeb] with model bytes.
  static Future<MiliTts> open({
    required String voiceModelPath,
    String? yomiModelPath,
  }) =>
      throw UnsupportedError(
          'MiliTts.open with file paths is native-only; use MiliTts.openWeb');

  /// Loads the WASM engine from [engineBaseUrl] (default: this
  /// repository's GitHub Pages) and the given model bytes.
  static Future<MiliTts> openWeb({
    required Uint8List voiceModelBytes,
    Uint8List? yomiModelBytes,
    String? engineBaseUrl,
  }) async {
    final tts = MiliTts._()
      .._voiceBytes = voiceModelBytes
      .._yomiBytes = yomiModelBytes
      .._engineBase = engineBaseUrl ?? _defaultEngineBase;
    await tts._startWorker();
    return tts;
  }

  Future<void> _startWorker() async {
    final script = '''
import init, { MiliEngine, reserve, wasm_memory } from '$_engineBase/mili_tts_web.js';
let engine = null;
self.onmessage = async (e) => {
  const msg = e.data;
  try {
    if (msg.cmd === 'open') {
      await init({ module_or_path: '$_engineBase/mili_tts_web_bg.wasm' });
      engine = new MiliEngine();
      if (msg.yomi) engine.load_yomi(new Uint8Array(msg.yomi));
      const voice = new Uint8Array(msg.voice);
      const ptr = reserve(voice.length);
      new Uint8Array(wasm_memory().buffer, ptr, voice.length).set(voice);
      engine.load_voice();
      self.postMessage({ id: msg.id, result: { sampleRate: engine.sample_rate() } });
    } else if (msg.cmd === 'synthesize') {
      const speech = engine.synthesize(msg.text, msg.speed, msg.pitchShift, msg.seed);
      const pcm = speech.audio();
      self.postMessage(
        { id: msg.id, result: { pcm: pcm.buffer, timings: speech.timings_json() } },
        [pcm.buffer]);
    }
  } catch (err) {
    self.postMessage({ id: msg.id, error: String(err && err.message || err) });
  }
};
''';
    final blob = web.Blob(
      [script.toJS as JSAny].toJS,
      web.BlobPropertyBag(type: 'text/javascript'),
    );
    final url = web.URL.createObjectURL(blob);
    final worker = web.Worker(url.toJS, web.WorkerOptions(type: 'module'));
    _worker = worker;
    worker.onmessage = (web.MessageEvent event) {
      final data = (event.data as JSObject).dartify() as Map;
      final id = data['id'] as int;
      final completer = _pending.remove(id);
      if (completer == null) return;
      if (data['error'] != null) {
        completer.completeError(MiliTtsException('${data['error']}'));
      } else {
        completer.complete(data['result']);
      }
    }.toJS;
    worker.onerror = (web.Event event) {
      for (final c in _pending.values) {
        if (!c.isCompleted) {
          c.completeError(MiliTtsException('web worker error'));
        }
      }
      _pending.clear();
    }.toJS;

    final result = await _send({
      'cmd': 'open',
      'voice': _voiceBytes!.buffer,
      'yomi': _yomiBytes?.buffer,
    }) as Map;
    sampleRate = result['sampleRate'] as int;
  }

  Future<Object?> _send(Map<String, Object?> message) {
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _worker!.postMessage({...message, 'id': id}.jsify());
    return completer.future;
  }

  Future<MiliSynthesis> synthesize(
    String text, {
    double speed = 1.0,
    double pitchShift = 0.0,
    int seed = 42,
  }) async {
    if (_closed) throw MiliTtsException('MiliTts is closed');
    if (_worker == null) await _startWorker();
    final result = await _send({
      'cmd': 'synthesize',
      'text': text,
      'speed': speed,
      'pitchShift': pitchShift,
      'seed': seed,
    }) as Map;
    final pcmBuffer = result['pcm'] as ByteBuffer;
    final pcm = Float32List.view(pcmBuffer);
    final words = (jsonDecode(result['timings'] as String) as List)
        .map((w) => MiliWordTiming(
              utf16Start: (w['utf16_start'] as num).toInt(),
              utf16End: (w['utf16_end'] as num).toInt(),
              startMs: (w['start_ms'] as num).toInt(),
              endMs: (w['end_ms'] as num).toInt(),
              text: w['text'] as String,
            ))
        .toList();
    return MiliSynthesis(
      pcm: pcm,
      sampleRate: sampleRate,
      wavBytes: pcmToWav(pcm, sampleRate),
      words: words,
    );
  }

  /// Cancels in-flight synthesis by terminating the worker; it restarts
  /// (and reloads the models) lazily on the next [synthesize].
  Future<void> cancelCurrent() async {
    _worker?.terminate();
    _worker = null;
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
