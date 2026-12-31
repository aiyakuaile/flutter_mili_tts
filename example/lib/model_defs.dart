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
    required this.voiceId,
    required this.quant,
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

  /// Voice group: suqing / linxi / luchuan / yomi.
  final String voiceId;

  /// Quantization variant: q8_0 only (Q4_1/F16 deliberately not listed).
  final String quant;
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
    remotePath: 'mili-yomi-zh/mili-yomi-zh-q8_0.gguf',
    localName: 'mili-yomi-zh-q8_0.gguf',
    sha256: '3b0047ca00e52fbb7b19c74f8d8ccabff23720aa92dfbd1479df695614a54003',
    bytes: 3003648,
    displayName: '多音字模型 mili-yomi-zh · Q8_0（推荐）',
    purpose: '多音字读音与停顿，强烈建议下载（没有也能读，靠规则）',
    required: true,
    voiceId: 'yomi',
    quant: 'q8_0',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-suqing-q8_0.gguf',
    localName: 'mili-tts-zh-suqing-q8_0.gguf',
    sha256: '37d2f9f1754fe12b677038dc17d2cbfef2ca4c29d0d1af244312efb31af5c8f0',
    bytes: 5054688,
    displayName: '苏晴（女声） · Q8_0（推荐，音质与体积均衡）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: true,
    voiceId: 'suqing',
    quant: 'q8_0',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-linxi-q8_0.gguf',
    localName: 'mili-tts-zh-linxi-q8_0.gguf',
    sha256: '8896fa5bcf90febedffa89674152c9da0a23a58ae4e03b5997af30d185a0c12e',
    bytes: 5054688,
    displayName: '林溪（女声） · Q8_0（推荐，音质与体积均衡）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'linxi',
    quant: 'q8_0',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-luchuan-q8_0.gguf',
    localName: 'mili-tts-zh-luchuan-q8_0.gguf',
    sha256: '4628d5b23f1f43fc59fee7ba1264cd3b62963849cc3648ccb3e2e3e2db86193e',
    bytes: 5054688,
    displayName: '陆川（男声） · Q8_0（推荐，音质与体积均衡）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'luchuan',
    quant: 'q8_0',
  ),
];

/// All runtime GGUF files upstream ships at v0.2.0: 4 voice models
/// suqing/linxi/luchuan Q8_0 + yomi Q8_0 — Q8_0 is the only
/// variant listed (user decision: 去掉低的 Q4_1, F16 也不要).
/// The base/ training checkpoint and replay wavs are not runtime
/// models and are deliberately not listed.
const voiceIds = ['suqing', 'linxi', 'luchuan'];
const voiceNames = {
  'suqing': '苏晴（女声）',
  'linxi': '林溪（女声）',
  'luchuan': '陆川（男声）',
  'yomi': '多音字模型',
};

/// Variant preference when several are downloaded.
const quantPreference = ['q8_0'];
const yomiQuantPreference = ['q8_0'];

/// Required minimal set first (yomi + recommended voice), optional
/// variants after. modelFiles itself is ordered this way so the
/// download page and download-all both process required files first.
List<RemoteFile> get requiredFiles =>
    modelFiles.where((f) => f.required).toList();
List<RemoteFile> get optionalFiles =>
    modelFiles.where((f) => !f.required).toList();

List<RemoteFile> filesForVoice(String voiceId) =>
    modelFiles.where((f) => f.voiceId == voiceId).toList();
List<RemoteFile> get yomiFiles => filesForVoice('yomi');

/// The Q8_0 file for a voice.
RemoteFile fileForVoice(String voiceId) => filesForVoice(voiceId).single;

/// The yomi model file (Q8_0 only).
RemoteFile get yomiFile => yomiFiles.single;
