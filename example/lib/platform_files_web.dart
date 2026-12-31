// Web file handling for the example: model download via fetch with
// per-file progress, stored in the browser Cache API (whole-file
// retry; the Cache API has no partial state), SHA256 verified before
// caching so a truncated download never poisons the cache.
// Source rule: huggingface.co original address only, no mirrors.
// Every await is time-bounded (fetch headers, per-chunk stall,
// Cache API): a stalled connection or hung cache.put must surface
// as a retryable failure, never a row stuck in 校验中 forever.
// (Native IO layer has the same timeouts; web previously had none.)
import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_mili_tts/flutter_mili_tts.dart';
import 'package:web/web.dart' as web;

import 'model_defs.dart';

class ExampleFiles {
  ExampleFiles({Object? urlResolver});

  String? modelDir;
  final Map<String, Uint8List> _bytes = {};
  final Map<String, Future<void>> _inFlight = {};

  static const _cacheName = 'flutter_mili_tts_models_v1';

  Future<void> init() async {}

  List<RemoteFile> get allFiles => modelFiles;

  String _url(RemoteFile f) =>
      '${webMirrorHosts.first}/$mirrorRepo/resolve/$modelRevision/${f.remotePath}';

  static const _cacheTimeout = Duration(seconds: 10);

  Future<bool> checkFile(RemoteFile f) async {
    if (_bytes.containsKey(f.localName)) return true;
    try {
      final cache = await web.window.caches
          .open(_cacheName)
          .toDart
          .timeout(_cacheTimeout);
      final response =
          await cache.match(_url(f).toJS).toDart.timeout(_cacheTimeout);
      if (response == null) return false;
      final buffer =
          await response.arrayBuffer().toDart.timeout(_cacheTimeout);
      final bytes = buffer.toDart.asUint8List();
      if (bytes.length != f.bytes ||
          sha256.convert(bytes).toString() != f.sha256) {
        await cache.delete(_url(f).toJS).toDart.timeout(_cacheTimeout);
        return false;
      }
      _bytes[f.localName] = bytes;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> downloadOne(RemoteFile f, DlProgressCallback onProgress) {
    final existing = _inFlight[f.localName];
    if (existing != null) return existing;
    final future = _download(f, onProgress)
        .whenComplete(() => _inFlight.remove(f.localName));
    _inFlight[f.localName] = future;
    return future;
  }

  Future<void> _download(RemoteFile f, DlProgressCallback onProgress) async {
    if (await checkFile(f)) {
      onProgress(const DlProgress(1, '已下载，校验通过'));
      return;
    }
    final failures = <String>[];
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        onProgress(DlProgress(0, attempt == 0 ? '下载中…' : '重试中…'));
        final response = await web.window
            .fetch(_url(f).toJS)
            .toDart
            .timeout(const Duration(seconds: 30),
                onTimeout: () =>
                    throw TimeoutException('连接 huggingface.co 超时'));
        if (!response.ok) {
          throw Exception('HTTP ${response.status}');
        }
        final reader = response.body!.getReader() as web.ReadableStreamDefaultReader;
        final chunks = <Uint8List>[];
        var received = 0;
        while (true) {
          final result = await reader.read().toDart.timeout(
              const Duration(seconds: 30), onTimeout: () {
            // Abort the stalled stream so the retry starts clean
            // instead of joining this hung transfer.
            reader.cancel().toDart.ignore();
            throw TimeoutException('下载停滞（30 秒无数据）');
          });
          if (result.done) break;
          final chunk = (result.value as JSUint8Array).toDart;
          chunks.add(chunk);
          received += chunk.length;
          // received can exceed the pinned size only if content is
          // wrong; clamp so the bar never passes 100%.
          onProgress(DlProgress((received / f.bytes).clamp(0.0, 1.0)));
        }
        final bytes = Uint8List(received);
        var offset = 0;
        for (final chunk in chunks) {
          bytes.setRange(offset, offset + chunk.length, chunk);
          offset += chunk.length;
        }
        if (bytes.length != f.bytes) {
          throw Exception('大小不符（${bytes.length}/${f.bytes}）');
        }
        onProgress(const DlProgress(1, '校验 SHA256…'));
        if (sha256.convert(bytes).toString() != f.sha256) {
          throw Exception('SHA256 校验不符');
        }
        _bytes[f.localName] = bytes;
        try {
          final cache = await web.window.caches
              .open(_cacheName)
              .toDart
              .timeout(_cacheTimeout);
          await cache
              .put(
                _url(f).toJS,
                web.Response(bytes.toJS),
              )
              .toDart
              .timeout(_cacheTimeout);
        } catch (_) {
          // Cache is best-effort (incl. timeout); bytes are already
          // in memory, so synthesis works this session regardless.
        }
        onProgress(const DlProgress(1, '已下载，校验通过'));
        return;
      } catch (e) {
        failures.add('huggingface.co：$e');
      }
    }
    throw DownloadFailure(f.localName, failures);
  }

  Future<MiliTts> openTts(RemoteFile voice, RemoteFile? yomi) async {
    final voiceBytes = _bytes[voice.localName];
    if (voiceBytes == null) {
      throw StateError('voice not downloaded: ${voice.localName}');
    }
    return MiliTts.openWeb(
      voiceModelBytes: voiceBytes,
      yomiModelBytes: yomi == null ? null : _bytes[yomi.localName],
    );
  }

  String pathOf(RemoteFile f) => f.localName;
}
