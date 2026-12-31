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

  /// Voice group: suqing / linxi / luchuan / duo / yomi.
  final String voiceId;

  /// Quantization variant: q8_0 / q4_1 / f16.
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
    remotePath: 'mili-yomi-zh/mili-yomi-zh-q4_1.gguf',
    localName: 'mili-yomi-zh-q4_1.gguf',
    sha256: 'fe32d8f5f578ffae197ff47a2e3851adc4b15ceafe1a2394245f40fe69d10a7d',
    bytes: 1969088,
    displayName: '多音字模型 mili-yomi-zh · Q4_1（推荐，体积小）',
    purpose: '多音字读音与停顿，强烈建议下载（没有也能读，靠规则）',
    required: true,
    voiceId: 'yomi',
    quant: 'q4_1',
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
    remotePath: 'mili-tts-zh/mili-tts-zh-suqing-q4_1.gguf',
    localName: 'mili-tts-zh-suqing-q4_1.gguf',
    sha256: 'c6bb940ca0c409737e5ca47c06d633f72885dd107376e86d76daf6fef5ee25c3',
    bytes: 3102528,
    displayName: '苏晴（女声） · Q4_1（更小，音质略降）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'suqing',
    quant: 'q4_1',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-suqing-f16.gguf',
    localName: 'mili-tts-zh-suqing-f16.gguf',
    sha256: 'c4861ab99493179545defedc18cc09b0a30b0760ea6a5e6a49750d207b2e79fe',
    bytes: 9237888,
    displayName: '苏晴（女声） · F16（参考精度，体积最大）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'suqing',
    quant: 'f16',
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
    remotePath: 'mili-tts-zh/mili-tts-zh-linxi-q4_1.gguf',
    localName: 'mili-tts-zh-linxi-q4_1.gguf',
    sha256: '660d394d96e0090fcca4447ce86c29b2a008438078ad81f50e55cee1244af7fd',
    bytes: 3102528,
    displayName: '林溪（女声） · Q4_1（更小，音质略降）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'linxi',
    quant: 'q4_1',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-linxi-f16.gguf',
    localName: 'mili-tts-zh-linxi-f16.gguf',
    sha256: 'bb4e81970af8f813704cdbb8cb65ba2013cd254d3abd287746500ca48590024e',
    bytes: 9237888,
    displayName: '林溪（女声） · F16（参考精度，体积最大）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'linxi',
    quant: 'f16',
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
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-luchuan-q4_1.gguf',
    localName: 'mili-tts-zh-luchuan-q4_1.gguf',
    sha256: '8aea45a8042862a2a5e0b5f6671db5bc79955f125ce0905008e001ca040976f9',
    bytes: 3102528,
    displayName: '陆川（男声） · Q4_1（更小，音质略降）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'luchuan',
    quant: 'q4_1',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-luchuan-f16.gguf',
    localName: 'mili-tts-zh-luchuan-f16.gguf',
    sha256: '6643df2ffeec9528bdbeaeeb87bec373b272be632669ea7f48309802bf6ac138',
    bytes: 9237888,
    displayName: '陆川（男声） · F16（参考精度，体积最大）',
    purpose: '音色模型，任选一个音色的任一版本即可合成',
    required: false,
    voiceId: 'luchuan',
    quant: 'f16',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-duo-q8_0.gguf',
    localName: 'mili-tts-zh-duo-q8_0.gguf',
    sha256: '55d24491d83b1b980ed44ccd10b2164ae85eec790830e4600be697d961c8ab4b',
    bytes: 5056224,
    displayName: '双音色 duo（苏晴+陆川，旧版打包） · Q8_0（推荐，音质与体积均衡）',
    purpose: '旧版双音色打包模型；演示页用其默认音色（苏晴），插件暂不支持在包内切换陆川',
    required: false,
    voiceId: 'duo',
    quant: 'q8_0',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-duo-q4_1.gguf',
    localName: 'mili-tts-zh-duo-q4_1.gguf',
    sha256: '01d02a834a5ebca031d02beea7d9289cb66a4bc4555a3208d2f78b34c98a28fd',
    bytes: 3104064,
    displayName: '双音色 duo（苏晴+陆川，旧版打包） · Q4_1（更小，音质略降）',
    purpose: '旧版双音色打包模型；演示页用其默认音色（苏晴），插件暂不支持在包内切换陆川',
    required: false,
    voiceId: 'duo',
    quant: 'q4_1',
  ),
  RemoteFile(
    remotePath: 'mili-tts-zh/mili-tts-zh-duo-f16.gguf',
    localName: 'mili-tts-zh-duo-f16.gguf',
    sha256: '41572dcdd73d1c164d41774950a7e829c729a27b3ff32dfd3c04ca2536b863dd',
    bytes: 9239424,
    displayName: '双音色 duo（苏晴+陆川，旧版打包） · F16（参考精度，体积最大）',
    purpose: '旧版双音色打包模型；演示页用其默认音色（苏晴），插件暂不支持在包内切换陆川',
    required: false,
    voiceId: 'duo',
    quant: 'f16',
  ),
  RemoteFile(
    remotePath: 'mili-yomi-zh/mili-yomi-zh-q8_0.gguf',
    localName: 'mili-yomi-zh-q8_0.gguf',
    sha256: '3b0047ca00e52fbb7b19c74f8d8ccabff23720aa92dfbd1479df695614a54003',
    bytes: 3003648,
    displayName: '多音字模型 mili-yomi-zh · Q8_0（精度更高）',
    purpose: '多音字读音与停顿，强烈建议下载（没有也能读，靠规则）',
    required: false,
    voiceId: 'yomi',
    quant: 'q8_0',
  ),
];

/// All runtime GGUF files upstream ships at v0.2.0: 4 voice models
/// (suqing/linxi/luchuan/duo) x 3 quantizations + 2 yomi variants.
/// The base/ training checkpoint and replay wavs are not runtime
/// models and are deliberately not listed.
const voiceIds = ['suqing', 'linxi', 'luchuan', 'duo'];
const voiceNames = {
  'suqing': '苏晴（女声）',
  'linxi': '林溪（女声）',
  'luchuan': '陆川（男声）',
  'duo': '双音色 duo',
  'yomi': '多音字模型',
};

/// Variant preference when several are downloaded.
const quantPreference = ['q8_0', 'f16', 'q4_1'];
const yomiQuantPreference = ['q8_0', 'q4_1'];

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
