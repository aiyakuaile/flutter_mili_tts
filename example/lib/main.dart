// flutter_mili_tts example: 演示 (demo) + 下载 (downloads) pages
// sharing one download state. Each model file has its own row with
// purpose, size, progress bar and download/retry button.
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_mili_tts/flutter_mili_tts.dart';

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

class _FileState {
  bool downloaded = false;
  bool downloading = false;
  double progress = 0;
  String? note;
  String? error;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _files = ExampleFiles();
  final Map<String, _FileState> _states = {
    for (final f in modelFiles) f.localName: _FileState(),
  };
  final _player = AudioPlayer();
  final _textController = TextEditingController(
    text: '今天是二零二六年十二月三十一日，一行人去中国银行取钱。',
  );

  int _tab = 0;
  RemoteFile _voice = voiceFiles.first;
  MiliTts? _tts;
  RemoteFile? _loadedVoice;
  bool _busy = false;
  bool _playing = false;
  String _status = '正在检查已下载的模型…';
  MiliSynthesis? _last;
  String _lastText = '';
  int _highlightMs = -1;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;
  DateTime _lastUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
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

  @override
  void dispose() {
    _positionSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    _tts?.close();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _files.init();
    for (final f in modelFiles) {
      _states[f.localName]!.downloaded = await _files.checkFile(f);
    }
    if (!mounted) return;
    setState(() {
      _status = _ready ? '模型就绪，可以合成' : '请先到「下载」页下载音色和多音字模型';
    });
  }

  bool get _ready =>
      _states[_voice.localName]!.downloaded &&
      _states[yomiFile.localName]!.downloaded;

  void _onProgress(RemoteFile f, DlProgress p) {
    final state = _states[f.localName]!;
    // Monotonic high-water mark: progress never jumps back on
    // source switches or restarts; the note explains the hold.
    if (p.fraction > state.progress) state.progress = p.fraction;
    state.note = p.note;
    final now = DateTime.now();
    if (now.difference(_lastUiUpdate).inMilliseconds >= 120 ||
        p.fraction >= 1) {
      _lastUiUpdate = now;
      if (mounted) setState(() {});
    }
  }

  Future<void> _download(RemoteFile f) async {
    final state = _states[f.localName]!;
    if (state.downloading || state.downloaded) return;
    setState(() {
      state.downloading = true;
      state.error = null;
      state.progress = 0;
    });
    try {
      await _files.downloadOne(f, (p) => _onProgress(f, p));
      state.downloaded = true;
      state.progress = 1;
      state.note = '已下载，校验通过';
    } catch (e) {
      state.error = '$e';
    } finally {
      state.downloading = false;
      if (mounted) {
        setState(() {
          if (_ready) _status = '模型就绪，可以合成';
        });
      }
    }
  }

  Future<void> _downloadAll() async {
    for (final f in modelFiles) {
      if (!_states[f.localName]!.downloaded) {
        await _download(f);
        // Stop at the first failure instead of repeating the same
        // network error down every row.
        if (_states[f.localName]!.error != null) break;
      }
    }
  }

  Future<void> _synthesize() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _busy) return;
    if (!_ready) {
      setState(() {
        _tab = 1;
        _status = '请先下载所选音色和多音字模型';
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = '合成中…';
    });
    try {
      if (_tts == null || _loadedVoice != _voice) {
        await _tts?.close();
        _tts = await _files.openTts(_voice);
        _loadedVoice = _voice;
      }
      final result = await _tts!.synthesize(text);
      _last = result;
      _lastText = text;
      await _player.stop();
      await _player.play(BytesSource(result.wavBytes));
      if (mounted) {
        setState(() {
          _playing = true;
          _highlightMs = 0;
          _status =
              '合成完成：${result.duration.inMilliseconds} ms 音频，${result.words.length} 个词段时间戳';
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
      body: IndexedStack(
        index: _tab,
        children: [_buildDemo(), _buildDownloads()],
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
              subtitle: const Text('一个音色约 4.8 MiB，多音字模型约 1.9 MiB'),
              trailing: TextButton(
                onPressed: () => setState(() => _tab = 1),
                child: const Text('去下载'),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final voice in voiceFiles)
              ChoiceChip(
                label: Text(
                    '${voice.displayName}${_states[voice.localName]!.downloaded ? '' : '（未下载）'}'),
                selected: _voice == voice,
                onSelected: (_) => setState(() => _voice = voice),
              ),
          ],
        ),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('模型文件（逐个下载，支持断点续传与校验）',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            FilledButton(
              onPressed: _downloadAll,
              child: const Text('全部下载'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final f in modelFiles) _buildFileRow(f),
      ],
    );
  }

  Widget _buildFileRow(RemoteFile f) {
    final state = _states[f.localName]!;
    final sizeMiB = (f.bytes / 1024 / 1024).toStringAsFixed(2);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${f.displayName}${f.required ? '（必需）' : ''}',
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
                    state.error ??
                        state.note ??
                        (state.downloaded ? '已下载，校验通过' : '未下载'),
                    style: TextStyle(
                      color: state.error != null
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                if (!state.downloaded)
                  FilledButton.tonal(
                    onPressed: state.downloading ? null : () => _download(f),
                    child: Text(state.downloading
                        ? '${(state.progress * 100).toStringAsFixed(0)}%'
                        : (state.error != null ? '重试' : '下载')),
                  )
                else
                  const Icon(Icons.check_circle, color: Colors.green),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
