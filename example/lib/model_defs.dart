// Shared model definitions for the example (all platforms).
// Sizes and SHA256 are the real v0.2.0 files from kevinzhow/mili-tts
// on Hugging Face (Apache-2.0, ungated), verified by downloading them.

/// Per-file download progress: this file's own 0..1 fraction (never a
/// multi-file aggregate); [note] explains non-obvious states such as
/// resuming, switching source, or verifying.
class DlProgress {
  const DlProgress(this.fraction, [this.note]);
  final double fraction;
  final String? note;
}

typedef DlProgressCallback = void Function(DlProgress progress);

class DownloadFailure implements Exception {
  DownloadFailure(this.fileName, this.attempts);
  final String fileName;
  final List<String> attempts;
  @override
  String toString() => '下载 $fileName 失败（共尝试 ${attempts.length} 次）：\n'
      '${attempts.join('\n')}\n'
      '请检查网络后点重试；已下载的部分会保留并断点续传。';
}

class RemoteFile {
  const RemoteFile({
    required this.remotePath,
    required this.localName,
    required this.sha256,
    required this.bytes,
    required this.displayName,
    required this.purpose,
    required this.required,
  });
  final String remotePath;
  final String localName;
  final String sha256;
  final int bytes;
  final String displayName;
  final String purpose;

  /// Required files gate synthesis; voices are downloaded on demand
  /// (at least one voice is needed, marked required individually in UI
  /// copy rather than here).
  final bool required;
}

const mirrorRepo = 'kevinzhow/mili-tts';
const modelRevision = 'v0.2.0';

/// Native: hf-mirror first for mainland-China networks, official host
/// as fallback. Web: official host only (hf-mirror sends no CORS
/// headers, browsers block it; huggingface.co and its CDN do).
const mirrorHosts = ['https://hf-mirror.com', 'https://huggingface.co'];
const webMirrorHosts = ['https://huggingface.co'];

const modelFiles = [
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-suqing-q8_0.gguf',
    localName: 'mili-tts-zh-suqing-q8_0.gguf',
    sha256:
        '37d2f9f1754fe12b677038dc17d2cbfef2ca4c29d0d1af244312efb31af5c8f0',
    bytes: 5054688,
    displayName: '苏晴（女声）',
    purpose: '音色模型，合成必需（任选一个音色即可）',
    required: true,
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-linxi-q8_0.gguf',
    localName: 'mili-tts-zh-linxi-q8_0.gguf',
    sha256:
        '8896fa5bcf90febedffa89674152c9da0a23a58ae4e03b5997af30d185a0c12e',
    bytes: 5054688,
    displayName: '林溪（女声）',
    purpose: '音色模型，按需下载',
    required: false,
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-luchuan-q8_0.gguf',
    localName: 'mili-tts-zh-luchuan-q8_0.gguf',
    sha256:
        '4628d5b23f1f43fc59fee7ba1264cd3b62963849cc3648ccb3e2e3e2db86193e',
    bytes: 5054688,
    displayName: '陆川（男声）',
    purpose: '音色模型，按需下载',
    required: false,
  ),
  RemoteFile(
    remotePath: 'mili-yomi-zh/mili-yomi-zh-q4_1.gguf',
    localName: 'mili-yomi-zh-q4_1.gguf',
    sha256:
        'fe32d8f5f578ffae197ff47a2e3851adc4b15ceafe1a2394245f40fe69d10a7d',
    bytes: 1969088,
    displayName: '多音字模型 mili-yomi-zh',
    purpose: '多音字读音与停顿，强烈建议下载（没有也能读，靠规则）',
    required: true,
  ),
];

RemoteFile get yomiFile => modelFiles.last;
List<RemoteFile> get voiceFiles => modelFiles.sublist(0, 3);
