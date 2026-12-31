## 0.1.0

- Initial release: on-device Mandarin Chinese TTS (mili-tts) for
  Android, iOS, macOS, Windows, Linux and Web.
- Prebuilt Rust engine libraries downloaded at build time from this
  repository's GitHub Releases (SHA256-verified); no Rust toolchain
  needed by consuming apps.
- Worker-isolate synthesis returning 24 kHz PCM, WAV bytes and word
  timestamps; cancel by worker restart.
- Example app with per-file model downloads (3 voices + polyphone
  model), resume, SHA256 verification and word highlighting.
