import 'dart:typed_data';

/// Plugin version. Keep in sync with pubspec.yaml and
/// prebuilt_version.txt (the single source the build scripts read).
const String miliTtsVersion = '0.1.1';

/// Upstream model release the example pins (kevinzhow/mili-tts on
/// Hugging Face, Apache-2.0, ungated).
const String miliTtsModelRevision = 'v0.2.0';

/// Built-in Mandarin voices. Each is its own ~4.82 MiB Q8_0 GGUF file.
class MiliVoice {
  const MiliVoice(this.id, this.displayName, this.fileName);
  final String id;
  final String displayName;
  final String fileName;
}

const List<MiliVoice> miliVoices = [
  MiliVoice('suqing', '苏晴（女声）', 'mili-tts-zh-suqing-q8_0.gguf'),
  MiliVoice('linxi', '林溪（女声）', 'mili-tts-zh-linxi-q8_0.gguf'),
  MiliVoice('luchuan', '陆川（男声）', 'mili-tts-zh-luchuan-q8_0.gguf'),
];

/// Polyphone/prosody model file (Q4_1, ~1.88 MiB). Optional but
/// strongly recommended: it cuts polyphone misreads to ~1.5%.
const String miliYomiFileName = 'mili-yomi-zh-q4_1.gguf';

class MiliTtsException implements Exception {
  MiliTtsException(this.message);
  final String message;
  @override
  String toString() => 'MiliTtsException: $message';
}

/// One timed span of the input text (UTF-16 offsets, like Dart strings).
class MiliWordTiming {
  const MiliWordTiming({
    required this.utf16Start,
    required this.utf16End,
    required this.startMs,
    required this.endMs,
    required this.text,
  });
  final int utf16Start;
  final int utf16End;
  final int startMs;
  final int endMs;
  final String text;
}

/// Result of one synthesis: mono PCM plus word timings.
class MiliSynthesis {
  const MiliSynthesis({
    required this.pcm,
    required this.sampleRate,
    required this.wavBytes,
    required this.words,
  });

  /// Mono float PCM in [-1, 1] at [sampleRate] (24000).
  final Float32List pcm;
  final int sampleRate;

  /// The same audio as a complete 16-bit WAV file, ready to play or save.
  final Uint8List wavBytes;

  /// Word timings for highlight-as-it-speaks UIs.
  final List<MiliWordTiming> words;

  Duration get duration =>
      Duration(milliseconds: (pcm.length * 1000 / sampleRate).round());
}

/// Builds a 16-bit mono WAV from float PCM (web path; native returns WAV
/// from the engine directly).
Uint8List pcmToWav(Float32List pcm, int sampleRate) {
  final data = ByteData(44 + pcm.length * 2);
  void str(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + pcm.length * 2, Endian.little);
  str(8, 'WAVEfmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, pcm.length * 2, Endian.little);
  for (var i = 0; i < pcm.length; i++) {
    final v = (pcm[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(44 + i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}
