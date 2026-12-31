import 'dart:typed_data';

import 'mili_tts_common.dart';

/// Stub for platforms with neither dart:io nor web interop.
class MiliTts {
  static String get version => miliTtsVersion;

  List<String> voices = const [];
  int sampleRate = 24000;

  static Future<MiliTts> open({
    required String voiceModelPath,
    String? yomiModelPath,
  }) =>
      throw UnsupportedError('flutter_mili_tts: unsupported platform');

  static Future<MiliTts> openWeb({
    required Uint8List voiceModelBytes,
    Uint8List? yomiModelBytes,
    String? engineBaseUrl,
  }) =>
      throw UnsupportedError('flutter_mili_tts: unsupported platform');

  Future<MiliSynthesis> synthesize(
    String text, {
    double speed = 1.0,
    double pitchShift = 0.0,
    int seed = 42,
  }) =>
      throw UnsupportedError('flutter_mili_tts: unsupported platform');

  Future<void> cancelCurrent() async {}
  Future<void> close() async {}
}
