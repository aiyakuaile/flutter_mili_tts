//! mili-tts Mandarin speech in one WebAssembly module for
//! flutter_mili_tts: zh_frontend + optional mili-yomi-zh + voice model.
//! Adapted from upstream mili-tts web/wasm (Apache-2.0).

use chibi_core::memory;
use chibi_tts::model::{Model, Options};
use wasm_bindgen::prelude::*;
use zh_frontend::symbols::symbol_id;
use zh_frontend::{align_sentence_durations, MiliYomiZh, ZhFrontend};

const MAX_CHARS: usize = 60;

fn error(message: impl AsRef<str>) -> JsError {
    JsError::new(message.as_ref())
}

#[wasm_bindgen]
pub struct Speech {
    audio: Vec<f32>,
    timings_json: String,
}

#[wasm_bindgen]
impl Speech {
    pub fn audio(&self) -> Vec<f32> {
        self.audio.clone()
    }

    /// JSON array of {utf16_start, utf16_end, start_ms, end_ms, text},
    /// same shape as the native engine's timestamps.
    pub fn timings_json(&self) -> String {
        self.timings_json.clone()
    }
}

#[wasm_bindgen]
pub struct MiliEngine {
    frontend: ZhFrontend,
    yomi: Option<MiliYomiZh>,
    voice: Option<Model<'static>>,
}

impl Default for MiliEngine {
    fn default() -> Self {
        Self::new()
    }
}

#[wasm_bindgen]
impl MiliEngine {
    #[wasm_bindgen(constructor)]
    pub fn new() -> MiliEngine {
        MiliEngine {
            frontend: ZhFrontend::new(),
            yomi: None,
            voice: None,
        }
    }

    pub fn load_yomi(&mut self, gguf: &[u8]) -> Result<(), JsError> {
        self.yomi = Some(MiliYomiZh::from_bytes(gguf).map_err(error)?);
        Ok(())
    }

    /// Loads the voice GGUF previously written where `reserve` pointed
    /// (chibi-core memory exports, same dance as upstream demo).
    pub fn load_voice(&mut self) -> Result<(), JsError> {
        let bytes = memory::take_reserved().ok_or_else(|| error("call reserve first"))?;
        let file = chibi_core::gguf::read(bytes).map_err(error)?;
        self.voice = Some(Model::new(&file).map_err(error)?);
        Ok(())
    }

    pub fn sample_rate(&self) -> u32 {
        self.voice
            .as_ref()
            .map_or(24_000, |v| v.config.sample_rate as u32)
    }

    pub fn synthesize(
        &self,
        text: &str,
        speed: f32,
        pitch_shift: f32,
        seed: u32,
    ) -> Result<Speech, JsError> {
        let voice = self.voice.as_ref().ok_or_else(|| error("call load_voice first"))?;
        let sentences = match &self.yomi {
            Some(yomi) => self
                .frontend
                .frontend_sentences_with_neural(text, MAX_CHARS, yomi),
            None => self.frontend.frontend_sentences(text, MAX_CHARS),
        };
        let mut audio: Vec<f32> = Vec::new();
        let mut spans_and_durations: Vec<(Vec<Option<zh_frontend::TextSpan>>, Vec<usize>)> =
            Vec::new();
        for sentence in &sentences {
            let ids = sentence
                .symbols
                .iter()
                .map(|s| {
                    symbol_id(s)
                        .map(usize::from)
                        .ok_or_else(|| error(format!("unknown symbol {s}")))
                })
                .collect::<Result<Vec<_>, _>>()?;
            let tones: Vec<usize> = sentence.tones.iter().map(|&t| usize::from(t)).collect();
            let options = Options {
                voice: 0,
                speed,
                pitch_shift,
                pitch_range: 1.0,
                seed,
            };
            let out = voice
                .synthesize::<String>(&ids, &tones, &options, None, None, Ok)
                .map_err(error)?;
            audio.extend_from_slice(&out.audio);
            spans_and_durations.push((sentence.symbol_spans.clone(), out.durations.clone()));
        }
        let refs: Vec<(&[Option<zh_frontend::TextSpan>], &[usize])> = spans_and_durations
            .iter()
            .map(|(s, d)| (s.as_slice(), d.as_slice()))
            .collect();
        let segments = align_sentence_durations(
            text,
            &refs,
            voice.config.sample_rate as u32,
            voice.config.hop as usize,
        )
        .map_err(error)?;
        let timings_json = serde_json::to_string(&segments).map_err(|e| error(e.to_string()))?;
        Ok(Speech {
            audio,
            timings_json,
        })
    }
}
