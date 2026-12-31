import 'package:flutter_mili_tts/flutter_mili_tts.dart';

import 'model_defs.dart';

class ExampleFiles {
  ExampleFiles({Object? urlResolver});
  String? modelDir;
  Future<void> init() async {}
  List<RemoteFile> get allFiles => modelFiles;
  Future<bool> checkFile(RemoteFile f) async => false;
  Future<void> downloadOne(RemoteFile f, DlProgressCallback onProgress) =>
      throw UnsupportedError('unsupported platform');
  Future<MiliTts> openTts(RemoteFile voice, RemoteFile? yomi) =>
      throw UnsupportedError('unsupported platform');
  String pathOf(RemoteFile f) => f.localName;
}
