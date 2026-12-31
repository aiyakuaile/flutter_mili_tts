// flutter_mili_tts example: 演示 (demo) + 下载 (downloads) pages
// sharing one download state. Each model file has its own row with
// purpose, size, progress bar and download/retry button.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_mili_tts/flutter_mili_tts.dart';

import 'download_store.dart';
import 'model_defs.dart';
import 'platform_files.dart';

void main() => runApp(const MiliExampleApp());

class MiliExampleApp extends StatelessWidget {
  const MiliExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'mili-tts 示例',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.store});

  /// Injectable for tests; normally created from [ExampleFiles].
  final DownloadStore? store;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _files = ExampleFiles();
  late final DownloadStore _store = widget.store ??
      DownloadStore(
        checkFile: _files.checkFile,
        downloadFile: _files.downloadOne,
      );
  final _player = AudioPlayer();
  final _textController = TextEditingController(
    text: '今天是二零二六年十二月三十一日，一行人去中国银行取钱。',
  );

  int _tab = 0;
  String _voiceId = 'suqing';
  MiliTts? _tts;
  String? _loadedVoiceKey;
  bool _busy = false;
  bool _playing = false;
  String _status = '正在检查已下载的模型…';
  MiliSynthesis? _last;
  String _lastText = '';
  int _highlightMs = -1;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onStoreChanged);
    _init();
    _positionSub = _player.onPositionChanged.listen((pos) {
      if (mounted) setState(() => _highlightMs = pos.inMilliseconds);
    });
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _highlightMs = -1;
        });
      }
    });
  }

  void _onStoreChanged() {
    if (!mounted) return;
    setState(() {
      if (_ready && !_busy) _status = '模型就绪，可以合成';
    });
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _positionSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    _tts?.close();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _files.init();
    await _store.init();
    if (!mounted) return;
    setState(() {
      _status = _ready ? '模型就绪，可以合成' : '请先到「下载」页下载音色和多音字模型';
    });
  }

  RemoteFile get _selectedVoiceFile => fileForVoice(_voiceId);
  bool get _ready => _store.readyForVoice(_voiceId);

  String get _selectionLabel =>
      '${voiceNames[_voiceId]} Q8_0（${_selectedVoiceFile.localName}）'
      '+ 多音字 Q8_0（${yomiFile.localName}）';

  Future<void> _synthesize() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _busy) return;
    if (!_ready) {
      setState(() {
        _tab = 1;
        _status = '所选音色还没下载：$_selectionLabel';
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = '合成中…';
    });
    try {
      final voiceFile = _selectedVoiceFile;
      final yomi = _store.bestYomiFile()!;
      final loadKey = '${voiceFile.localName}|${yomi.localName}';
      final loadWatch = Stopwatch()..start();
      if (_tts == null || _loadedVoiceKey != loadKey) {
        await _tts?.close();
        _tts = await _files.openTts(voiceFile, yomi);
        _loadedVoiceKey = loadKey;
      }
      loadWatch.stop();
      final synthWatch = Stopwatch()..start();
      final result = await _tts!.synthesize(text);
      synthWatch.stop();
      _last = result;
      _lastText = text;
      await _player.stop();
      await _player.play(BytesSource(result.wavBytes));
      if (mounted) {
        setState(() {
          _playing = true;
          _highlightMs = 0;
          final synthMs = synthWatch.elapsedMilliseconds;
          final rtf = synthMs == 0
              ? '-'
              : (result.duration.inMilliseconds / synthMs)
                  .toStringAsFixed(1);
          _status = '合成完成：$_selectionLabel\n'
              '合成耗时 $synthMs ms，音频 ${result.duration.inMilliseconds} ms，'
              '实时倍率 $rtf×'
              '${loadWatch.elapsedMilliseconds > 0 ? '，加载耗时 ${loadWatch.elapsedMilliseconds} ms' : ''}'
              '，${result.words.length} 个词段时间戳';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = '合成失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    await _tts?.cancelCurrent();
    await _player.stop();
    if (mounted) {
      setState(() {
        _playing = false;
        _busy = false;
        _highlightMs = -1;
        _status = '已停止';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('mili-tts 中文语音合成示例')),
      body: ListenableBuilder(
        listenable: _store,
        builder: (context, _) => IndexedStack(
          index: _tab,
          children: [_buildDemo(), _buildDownloads()],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.record_voice_over), label: '演示'),
          NavigationDestination(icon: Icon(Icons.download), label: '下载'),
        ],
      ),
    );
  }

  Widget _buildDemo() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!_ready)
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('模型还没下载完'),
              subtitle: Text('所选音色还没下载：$_selectionLabel'),
              trailing: TextButton(
                onPressed: () => setState(() => _tab = 1),
                child: const Text('去下载'),
              ),
            ),
          ),
        const SizedBox(height: 12),
        const Text('音色', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final id in voiceIds)
              ChoiceChip(
                key: ValueKey('voice-$id'),
                label: Text(
                    '${voiceNames[id]}${_store.voiceDownloaded(id) ? '' : '（未下载）'}'),
                selected: _voiceId == id,
                onSelected: (_) => setState(() {
                  _voiceId = id;
                  if (!_busy) {
                    _status = _ready
                        ? '模型就绪，可以合成'
                        : '所选音色还没下载：$_selectionLabel';
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('将使用模型：$_selectionLabel',
            style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 12),
        TextField(
          controller: _textController,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: '要合成的中文文本',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _synthesize,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow),
              label: const Text('合成并播放'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: (_busy || _playing) ? _stop : null,
              icon: const Icon(Icons.stop),
              label: const Text('停止'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(_status),
        if (_last != null) ...[
          const SizedBox(height: 16),
          const Text('逐词高亮（按时间戳）',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _buildHighlight(),
        ],
        const SizedBox(height: 16),
        Text(
          '插件版本 $miliTtsVersion · 模型 kevinzhow/mili-tts $modelRevision'
          '${kIsWeb ? ' · Web 引擎经 GitHub Pages 加载，模型从 huggingface.co 下载' : ''}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildHighlight() {
    final words = _last!.words;
    if (words.isEmpty) return Text(_lastText);
    final spans = <TextSpan>[];
    var cursor = 0;
    for (final word in words) {
      if (word.utf16Start > cursor) {
        spans.add(
            TextSpan(text: _lastText.substring(cursor, word.utf16Start)));
      }
      final active =
          _highlightMs >= word.startMs && _highlightMs < word.endMs;
      spans.add(TextSpan(
        text: _lastText.substring(word.utf16Start, word.utf16End),
        style: active
            ? TextStyle(
                backgroundColor:
                    Theme.of(context).colorScheme.primaryContainer,
                fontWeight: FontWeight.bold,
              )
            : null,
      ));
      cursor = word.utf16End;
    }
    if (cursor < _lastText.length) {
      spans.add(TextSpan(text: _lastText.substring(cursor)));
    }
    return RichText(
      text: TextSpan(
        style: Theme.of(context).textTheme.bodyLarge,
        children: spans,
      ),
    );
  }

  Widget _buildDownloads() {
    final busy = _store.downloadingAll || _store.downloadingRequired;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('模型文件（逐个下载，支持断点续传与校验）',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: (busy || _store.requiredDownloaded)
                  ? null
                  : _store.downloadRequired,
              child: Text(_store.downloadingRequired
                  ? '下载中…'
                  : (_store.requiredDownloaded
                      ? '必需模型已下载'
                      : '下载必需模型（${requiredFiles.length} 个，约 '
                          '${(requiredFiles.fold<int>(0, (a, f) => a + f.bytes) / 1024 / 1024).toStringAsFixed(1)} MiB）')),
            ),
            OutlinedButton(
              onPressed:
                  (busy || _store.allDownloaded) ? null : _store.downloadAll,
              child: Text(_store.downloadingAll
                  ? '下载中…'
                  : (_store.allDownloaded
                      ? '已全部下载'
                      : '全部下载（${modelFiles.length} 个文件，约 '
                          '${(modelFiles.fold<int>(0, (a, f) => a + f.bytes) / 1024 / 1024).toStringAsFixed(0)} MiB）')),
            ),
          ],
        ),
        if (_store.summary != null) ...[
          const SizedBox(height: 8),
          Text(_store.summary!),
        ],
        const SizedBox(height: 16),
        const Text('必需下载（下完即可合成）',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text('多音字模型 + 推荐音色苏晴 Q8_0。'),
        const SizedBox(height: 8),
        for (final f in requiredFiles) _buildFileRow(f),
        const SizedBox(height: 16),
        const Text('可选下载（按需）',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text(
          '其他音色（均为 Q8_0）。任选一个音色加多音字模型即可合成。'
          'base 训练底座与回放音频不是运行时模型，不在此列。',
        ),
        for (final id in [...voiceIds, 'yomi']) ...[
          if (optionalFiles.any((f) => f.voiceId == id)) ...[
            const SizedBox(height: 16),
            Text(voiceNames[id]!,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final f in optionalFiles.where((f) => f.voiceId == id))
              _buildFileRow(f),
          ],
        ],
      ],
    );
  }

  Widget _buildFileRow(RemoteFile f) {
    final state = _store.stateOf(f);
    final sizeMiB = (f.bytes / 1024 / 1024).toStringAsFixed(2);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(f.required ? '必需' : '可选'),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: f.required
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    f.displayName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text('$sizeMiB MiB'),
              ],
            ),
            const SizedBox(height: 4),
            Text(f.purpose),
            Text(f.localName, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: state.downloaded ? 1 : state.progress,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    // Status text derives from the settled state
                    // first: a progress note must never claim
                    // 已下载 while the row is still downloading.
                    state.downloaded
                        ? '已下载，校验通过'
                        : (state.error ??
                            (state.downloading
                                ? (state.note ?? '下载中…')
                                : '未下载')),
                    style: TextStyle(
                      color: state.error != null
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                // Single trailing rule for every row:
                // downloaded => green check, downloading =>
                // spinner + percent (never a 100% pill; at 100%
                // the file is still verifying/saving),
                // failed => retry, otherwise => download.
                if (state.downloaded)
                  const Icon(Icons.check_circle, color: Colors.green)
                else if (state.downloading)
                  FilledButton.tonal(
                    onPressed: null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 6),
                        Text(state.progress >= 1
                            ? (state.note ?? '校验中…')
                            : '${(state.progress * 100).floor()}%'),
                      ],
                    ),
                  )
                else
                  FilledButton.tonal(
                    onPressed: () => _store.download(f),
                    child: Text(state.error != null ? '重试' : '下载'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
