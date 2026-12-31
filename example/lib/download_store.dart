// Single source of truth for example download state.
//
// Both pages (演示 / 下载) listen to this store; every transition
// (init check, download start, progress, complete, failure,
// download-all start/finish) notifies, so the demo page banner and
// voice chips flip the moment a download finishes — no app refresh,
// no stale booleans cached in a page State.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'model_defs.dart';

typedef CheckFileFn = Future<bool> Function(RemoteFile file);
typedef DownloadFileFn = Future<void> Function(
    RemoteFile file, DlProgressCallback onProgress);

enum FileDownloadStatus { unknown, notDownloaded, downloading, downloaded, failed }

class FileDownloadState {
  FileDownloadStatus status = FileDownloadStatus.unknown;
  double progress = 0;
  String? note;
  String? error;

  bool get downloaded => status == FileDownloadStatus.downloaded;
  bool get downloading => status == FileDownloadStatus.downloading;
}

class DownloadStore extends ChangeNotifier {
  DownloadStore({
    required this.checkFile,
    required this.downloadFile,
    this.stallTimeout = const Duration(seconds: 45),
  });

  final CheckFileFn checkFile;
  final DownloadFileFn downloadFile;

  /// Watchdog: if a download reports no progress for this long
  /// (network stall at 100%, hung verify/cache step on web), the
  /// row settles as failed with a timeout error instead of
  /// spinning in 校验中 forever. Progress callbacks reset it, so
  /// slow-but-moving downloads are never cut off.
  final Duration stallTimeout;

  final Map<String, FileDownloadState> _states = {
    for (final f in modelFiles) f.localName: FileDownloadState(),
  };

  bool _initialized = false;
  bool _downloadingAll = false;
  bool _downloadingRequired = false;

  /// In-flight single-file downloads, so a second caller (e.g.
  /// download-all started while a row download is running) awaits
  /// the same transfer instead of skipping the file and racing
  /// ahead to later rows.
  final Map<String, Future<bool>> _inFlight = {};
  String? _summary;
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  bool get initialized => _initialized;
  bool get downloadingAll => _downloadingAll;
  bool get downloadingRequired => _downloadingRequired;
  bool get requiredDownloaded => requiredFiles.every(isDownloaded);

  /// Honest download-all summary: null until a run finishes.
  String? get summary => _summary;

  FileDownloadState stateOf(RemoteFile f) => _states[f.localName]!;
  bool isDownloaded(RemoteFile f) => stateOf(f).downloaded;
  bool get anyDownloading => _states.values.any((s) => s.downloading);
  bool get allDownloaded => modelFiles.every(isDownloaded);

  /// Best downloaded variant of [voiceId] by quant preference
  /// (Q8_0 only), or null when not downloaded.
  RemoteFile? bestVoiceFile(String voiceId) {
    for (final q in quantPreference) {
      for (final f in filesForVoice(voiceId)) {
        if (f.quant == q && isDownloaded(f)) return f;
      }
    }
    return null;
  }

  /// Downloaded yomi model (Q8_0 only), or null.
  RemoteFile? bestYomiFile() => isDownloaded(yomiFile) ? yomiFile : null;

  bool voiceDownloaded(String voiceId) => bestVoiceFile(voiceId) != null;

  /// Synthesis-ready for [voiceId]: any variant of that voice plus
  /// the yomi model.
  bool readyForVoice(String voiceId) =>
      voiceDownloaded(voiceId) && bestYomiFile() != null;


  /// Startup check (disk / web Cache API). Never overwrites a state
  /// a download already settled while the check was in flight.
  Future<void> init() async {
    for (final f in modelFiles) {
      final state = stateOf(f);
      if (state.status != FileDownloadStatus.unknown) continue;
      bool ok;
      try {
        ok = await checkFile(f);
      } catch (_) {
        ok = false;
      }
      // A download may have started/finished during the await.
      if (state.status != FileDownloadStatus.unknown) continue;
      state.status = ok
          ? FileDownloadStatus.downloaded
          : FileDownloadStatus.notDownloaded;
      state.progress = ok ? 1 : 0;
      notifyListeners();
    }
    _initialized = true;
    notifyListeners();
  }

  void _onProgress(RemoteFile f, DlProgress p) {
    final state = stateOf(f);
    if (!state.downloading) return;
    final fraction = p.fraction.clamp(0.0, 1.0);
    if (fraction > state.progress) state.progress = fraction;
    // Platform layers report a completion note just before their
    // future resolves; the row must not claim 已下载 until the
    // store settles the state atomically in download().
    state.note = p.note == '已下载，校验通过' ? '校验通过，保存中…' : p.note;
    final now = DateTime.now();
    if (now.difference(_lastProgressNotify).inMilliseconds >= 120 ||
        p.fraction >= 1) {
      _lastProgressNotify = now;
      notifyListeners();
    }
  }

  /// Download one file. Returns true when the file is downloaded
  /// (already was, or just finished), false on failure. The error
  /// stays on this file's row only.
  Future<bool> download(RemoteFile f) {
    final state = stateOf(f);
    if (state.downloaded) return Future.value(true);
    final existing = _inFlight[f.localName];
    if (existing != null) return existing;
    final future = _downloadOnce(f);
    _inFlight[f.localName] = future;
    return future.whenComplete(() {
      if (identical(_inFlight[f.localName], future)) {
        _inFlight.remove(f.localName);
      }
    });
  }

  Future<bool> _downloadOnce(RemoteFile f) async {
    final state = stateOf(f);
    state.status = FileDownloadStatus.downloading;
    state.error = null;
    state.progress = 0;
    state.note = '下载中…';
    notifyListeners();
    // Race the platform download against a stall watchdog. The
    // platform future may still complete later (e.g. bytes land in
    // the web cache after all); that late completion is ignored
    // here — _onProgress drops callbacks once not downloading, and
    // a retry re-checks the cache/disk first.
    final completer = Completer<void>();
    Timer? watchdog;
    void armWatchdog() {
      watchdog?.cancel();
      watchdog = Timer(stallTimeout, () {
        if (!completer.isCompleted) {
          completer.completeError(TimeoutException(
              '下载停滞（${stallTimeout.inSeconds} 秒无进展），请检查网络后点重试'));
        }
      });
    }

    armWatchdog();
    downloadFile(f, (p) {
      armWatchdog();
      _onProgress(f, p);
    }).then((_) {
      if (!completer.isCompleted) completer.complete();
    }, onError: (Object e) {
      if (!completer.isCompleted) completer.completeError(e);
    });
    try {
      await completer.future;
      state.status = FileDownloadStatus.downloaded;
      state.progress = 1;
      state.note = '已下载，校验通过';
      state.error = null;
      return true;
    } catch (e) {
      state.status = FileDownloadStatus.failed;
      state.error = '$e';
      state.note = null;
      return false;
    } finally {
      watchdog?.cancel();
      notifyListeners();
    }
  }

  /// Download every not-yet-downloaded file, sequentially, each with
  /// its own row progress. A failure does not silently skip the rest:
  /// every remaining file is still attempted, failures are collected
  /// and reported in [summary] and on their own rows.
  Future<void> downloadAll() => _downloadSet(modelFiles, all: true);

  /// Download only the required minimal set (yomi + recommended
  /// voice) — enough to synthesize.
  Future<void> downloadRequired() =>
      _downloadSet(requiredFiles, all: false);

  Future<void> _downloadSet(List<RemoteFile> files,
      {required bool all}) async {
    if (_downloadingAll || _downloadingRequired) return;
    if (all) {
      _downloadingAll = true;
    } else {
      _downloadingRequired = true;
    }
    _summary = null;
    notifyListeners();
    final failed = <String>[];
    try {
      for (final f in files) {
        if (isDownloaded(f)) continue;
        final ok = await download(f);
        if (!ok && !isDownloaded(f)) failed.add(f.displayName);
      }
      _summary = failed.isEmpty
          ? (all ? '全部下载完成，校验通过' : '必需模型下载完成，可以合成')
          : '下载未完成，失败：${failed.join('、')}（其余文件已处理，可点各行重试）';
    } finally {
      _downloadingAll = false;
      _downloadingRequired = false;
      notifyListeners();
    }
  }
}
