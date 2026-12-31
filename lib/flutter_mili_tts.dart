/// On-device Mandarin Chinese TTS (mili-tts) for Flutter.
///
/// Native: prebuilt Rust engine via FFI, synthesis in a worker isolate.
/// Web: WASM engine loaded from this repository's GitHub Pages.
/// Model files (one ~5 MB voice GGUF, optional ~2 MB polyphone GGUF)
/// are downloaded by the app at runtime; see the example app.
library;

export 'src/mili_tts.dart';
