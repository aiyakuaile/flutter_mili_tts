# flutter_mili_tts

端侧中文语音合成 Flutter 插件，基于 [mili-tts](https://github.com/kevinzhow/mili-tts)（纯 Rust 中文前端 + GGUF 音色模型）。一个音色模型约 4.8 MiB，多音字模型约 1.9 MiB，24 kHz 输出，带逐词时间戳。

On-device Mandarin Chinese text-to-speech for Flutter, based on [mili-tts](https://github.com/kevinzhow/mili-tts). One voice model is ~4.8 MiB, the polyphone model ~1.9 MiB, output is 24 kHz with word timestamps.

## 特点 / Features

- **不用装 Rust**：原生库在本仓库 GitHub Actions 预编译，App 构建时自动下载并校验 SHA256（Android arm64/x86_64、iOS/macOS arm64、Windows/Linux x64+arm64）。Web 版 WASM 引擎经 GitHub Pages 加载。
  No Rust toolchain needed: native libraries are prebuilt in this repository's CI and downloaded + SHA256-verified at app build time. Web loads a WASM engine from GitHub Pages.
- **不卡 UI**：合成在 worker isolate（Web 为 Web Worker）里跑，可随时取消。
  Synthesis runs in a worker isolate / Web Worker and can be cancelled.
- **中文读法**：数字、日期、金额、百分比、电话号码自动读对；多音字模型把误读率降到约 1.5%；变调、儿化都处理。
  Mandarin frontend reads numbers/dates/currency correctly; the polyphone model cuts misreads to ~1.5%.
- **三个音色**：苏晴、林溪（女声）、陆川（男声），每个一个独立模型文件，按需下载。
  Three voices, each its own model file, downloaded on demand.
- **许可干净**：代码、模型、音色全 Apache-2.0，可商用。
  Apache-2.0 throughout, commercial use allowed.

## 限制 / Limitations

- 只有普通话；中英混说里的英文会逐字母读。
  Mandarin only; English words in mixed text are spelled out.
- 没有声音克隆（训练自己的音色走上游训练流程）。
  No voice cloning.
- iOS 16+ / macOS 13+，仅 arm64（模拟器 arm64 slice 已含）；Android minSdk 24，arm64 + x86_64。
  iOS 16+ / macOS 13+, arm64 only (arm64 simulator slice included); Android minSdk 24.

## 用法 / Usage

模型文件不打包进插件，由 App 运行时下载（见 example 的下载页实现：逐文件进度、断点续传、SHA256 校验、hf-mirror/官方源切换；Web 只走 huggingface.co 原始地址）。

Model files are downloaded by the app at runtime; see the example app for per-file progress, resume and SHA256 verification.

```dart
import 'package:flutter_mili_tts/flutter_mili_tts.dart';

final tts = await MiliTts.open(
  voiceModelPath: '/path/to/mili-tts-zh-suqing-q8_0.gguf',
  yomiModelPath: '/path/to/mili-yomi-zh-q4_1.gguf', // 可选，强烈建议
);

final result = await tts.synthesize('今天是二零二六年十二月三十一日。');
// result.pcm        Float32List, 24 kHz mono
// result.wavBytes   可直接播放/保存的 WAV
// result.words      逐词时间戳（utf16 偏移 + startMs/endMs）

await tts.cancelCurrent(); // 取消进行中的合成
await tts.close();
```

Web：

```dart
final tts = await MiliTts.openWeb(
  voiceModelBytes: voiceBytes,
  yomiModelBytes: yomiBytes,
  // engineBaseUrl 默认指向本仓库 GitHub Pages 的版本目录
);
```

## 模型下载地址 / Model files

上游 [kevinzhow/mili-tts](https://huggingface.co/kevinzhow/mili-tts)（Hugging Face，免登录），固定版本 `v0.2.0`：

运行时模型共 14 个文件，example 下载页全部列出（逐文件大小/SHA256/进度）：

- `mili-tts-zh/mili-tts-zh-{suqing,linxi,luchuan,duo}-{q8_0,q4_1,f16}.gguf`（4 个音色模型 × 3 种量化；duo 为旧版苏晴+陆川双音色打包）
- `mili-yomi-zh/mili-yomi-zh-{q4_1,q8_0}.gguf`（多音字模型 2 个版本）

合成只需一个音色的任一版本 + 一个多音字模型，推荐 Q8_0 音色 + Q4_1 多音字。`base/` 训练底座与回放音频不是运行时模型，不在下载页列出。

## Example

`example/` 是完整演示 App：底部「演示 / 下载」两页，下载页逐文件进度条，演示页选音色、合成播放、逐词高亮。

## 上游与许可 / Upstream & license

引擎来自 kevinzhow 的 [mili-tts](https://github.com/kevinzhow/mili-tts) 与 [chibi_tts_flutter](https://github.com/kevinzhow/chibi_tts_flutter)（版本固定见 `.github/workflows/build-prebuilt.yml` 与 `web/native/Cargo.toml`）。本仓库 Apache-2.0，归属见 [NOTICE](NOTICE)。
