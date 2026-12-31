// Hand-written FFI bindings for the upstream chibi_tts_ffi C ABI
// (kevinzhow/chibi_tts_flutter, rust/include/chibi_tts_ffi.h), Mandarin
// entry points only. The prebuilt library ships as libmili_tts.*.
import 'dart:ffi';

import 'package:ffi/ffi.dart';

final class ChibiTtsHandle extends Opaque {}

typedef CreateNative = Pointer<ChibiTtsHandle> Function(
    Pointer<Utf8>, Pointer<Utf8>, Pointer<Pointer<Utf8>>);
typedef CreateDart = Pointer<ChibiTtsHandle> Function(
    Pointer<Utf8>, Pointer<Utf8>, Pointer<Pointer<Utf8>>);

typedef SynthNative = Int32 Function(
    Pointer<ChibiTtsHandle>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Float,
    Float,
    Uint32,
    Pointer<Pointer<Uint8>>,
    Pointer<Size>,
    Pointer<Pointer<Utf8>>,
    Pointer<Pointer<Utf8>>);
typedef SynthDart = int Function(
    Pointer<ChibiTtsHandle>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    double,
    double,
    int,
    Pointer<Pointer<Uint8>>,
    Pointer<Size>,
    Pointer<Pointer<Utf8>>,
    Pointer<Pointer<Utf8>>);

typedef SampleRateNative = Int32 Function(Pointer<ChibiTtsHandle>);
typedef SampleRateDart = int Function(Pointer<ChibiTtsHandle>);

typedef VoicesNative = Pointer<Utf8> Function(Pointer<ChibiTtsHandle>);
typedef VoicesDart = Pointer<Utf8> Function(Pointer<ChibiTtsHandle>);

typedef FreeBufferNative = Void Function(Pointer<Uint8>, Size);
typedef FreeBufferDart = void Function(Pointer<Uint8>, int);

typedef FreeStringNative = Void Function(Pointer<Utf8>);
typedef FreeStringDart = void Function(Pointer<Utf8>);

typedef DestroyNative = Void Function(Pointer<ChibiTtsHandle>);
typedef DestroyDart = void Function(Pointer<ChibiTtsHandle>);

class MiliBindings {
  MiliBindings(DynamicLibrary lib)
      : createMandarin = lib.lookupFunction<CreateNative, CreateDart>(
            'chibi_tts_create_mandarin'),
        synthesizeWithTimestamps =
            lib.lookupFunction<SynthNative, SynthDart>(
                'chibi_tts_synthesize_mandarin_with_timestamps'),
        sampleRate = lib.lookupFunction<SampleRateNative, SampleRateDart>(
            'chibi_tts_sample_rate'),
        voicesCsv =
            lib.lookupFunction<VoicesNative, VoicesDart>('chibi_tts_voices_csv'),
        freeBuffer = lib.lookupFunction<FreeBufferNative, FreeBufferDart>(
            'chibi_tts_free_buffer'),
        freeString = lib.lookupFunction<FreeStringNative, FreeStringDart>(
            'chibi_tts_free_string'),
        destroy =
            lib.lookupFunction<DestroyNative, DestroyDart>('chibi_tts_destroy');

  final CreateDart createMandarin;
  final SynthDart synthesizeWithTimestamps;
  final SampleRateDart sampleRate;
  final VoicesDart voicesCsv;
  final FreeBufferDart freeBuffer;
  final FreeStringDart freeString;
  final DestroyDart destroy;
}
