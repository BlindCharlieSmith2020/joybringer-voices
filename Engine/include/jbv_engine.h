/*
 * JoyBringer Voices engine: a small C wrapper around eSpeak NG (with
 * NV Speech Player) and Flite, plus the text tricks used by the novelty voices.
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#ifndef JBV_ENGINE_H
#define JBV_ENGINE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Mono 16-bit samples owned by the caller; free with jbv_audio_free(). */
typedef struct {
    short *samples;
    int count;
    int sample_rate;
} jbv_audio;

/* Initialise eSpeak NG. data_parent is the directory that CONTAINS
 * the "espeak-ng-data" folder. Returns 0 on success. Safe to call again. */
int jbv_espeak_init(const char *data_parent);

/* Synthesise with eSpeak NG. voice is a name such as "en-NZ+klatt6".
 * rate_wpm 80..450, pitch 0..100 (50 = voice default), range 0..100,
 * word_gap in units of 10 ms. Returns 0 on success. */
int jbv_espeak_synth(const char *voice, const char *utf8_text,
                     int rate_wpm, int pitch, int range, int word_gap,
                     jbv_audio *out);

/* Synthesise with a built-in Flite voice: "kal", "kal16", "awb", "rms", "slt".
 * rate_mult: 1.0 normal, 2.0 twice as fast. pitch_mult scales the F0 target.
 * Returns 0 on success. */
int jbv_flite_synth(const char *voice, const char *utf8_text,
                    float rate_mult, float pitch_mult, jbv_audio *out);

/* Native SAM (Software Automatic Mouth) renderer. Parameters are SAM's
 * 0..255 pitch/speed/mouth/throat controls; inflection is reserved for the
 * JoyBringer-facing API and currently maps to SAM's classic renderer. */
int jbv_sam_synth(const char *utf8_text, int pitch, int speed, int mouth, int throat,
                  int singmode, int inflection, jbv_audio *out);

void jbv_audio_free(jbv_audio *a);

/* IPA phonemes for Kokoro, made with eSpeak NG. voice is e.g. "en-US" or
 * "en-GB-x-rp". Punctuation , . ! ? ; : is kept between clauses so the neural
 * voice gets phrasing. Result is malloc'd UTF-8; free with jbv_free(). */
char *jbv_espeak_ipa(const char *voice, const char *utf8_text);

/* Retro "8-bit" effect, written from scratch: sample-and-hold down to
 * target_hz, quantise to `bits` bits, then apply gain_percent with hard
 * clipping. Pass target_hz=0 or bits=0 to skip that stage. In place. */
void jbv_retro_crush(short *samples, int count, int sample_rate,
                     int target_hz, int bits, int gain_percent);

/* Kokoro-82M neural voice (ONNX Runtime). model_path is the .onnx file and
 * voices_dir holds the <voice>.bin style files. The session is created on
 * first use. Output is 24 kHz mono. Returns 0 on success; negative means
 * "not available" and the caller should fall back to another voice. */
int jbv_kokoro_init(const char *model_path, const char *voices_dir);
int jbv_kokoro_synth(const char *voice, const char *ipa_utf8, float speed, jbv_audio *out);
void jbv_kokoro_unload(void);

/* Māori pronunciation helpers (jbv_maori.c). */
int jbv_maori_is_word(const char *utf8_word, int nbytes);
/* Split text into runs of Māori / non-Māori words. Returns run count. */
int jbv_maori_runs(const char *utf8_text, int *starts, int *lens, int *is_maori, int max);
/* Replace Māori words with English-friendly respellings (for Flite/RHVoice). */
char *jbv_maori_respell(const char *utf8_text);
/* IPA like jbv_espeak_ipa, but Māori words use eSpeak NG's mi rules when maori != 0. */
char *jbv_espeak_ipa_mixed(const char *voice, const char *utf8_text, int maori);
/* Like jbv_espeak_synth, but Māori words are spoken with eSpeak NG's mi rules
 * (keeping the voice's variant) when maori != 0 and the voice is English. */
int jbv_espeak_synth_mixed(const char *voice, const char *utf8_text, int rate_wpm, int pitch,
                           int range, int word_gap, int maori, jbv_audio *out);

/* Piper-format VITS voice through ONNX Runtime (jbv_piper.c). 22,050 Hz. */
int jbv_piper_init(const char *model_path);
int jbv_piper_ids(const char *ipa, long long *ids, int max);
int jbv_piper_synth(const char *ipa, int speaker, float length_scale, float noise_scale,
                    float noise_w, jbv_audio *out);

/* Opt-in app-only OpenVoice Q8 timing test. It never routes audio to VoiceOver. */
typedef struct {
    int success;
    int frames;
    int output_samples;
    double encoder_load_ms;
    double converter_load_ms;
    double encoder_run_ms;
    double converter_run_ms;
    int warm_count;
    double converter_warm_avg_ms;
    double converter_warm_min_ms;
    double converter_warm_max_ms;
    int coreml_requested;
    int coreml_registered;
    int profile_requested;
    int profile_configured;
    int cache_requested;
    int cache_configured;
    char cache_directory[512];
    char diagnostic[512];
} jbv_openvoice_audit_result;
int jbv_openvoice_audit_run(const char *encoder_path, const char *converter_path,
                            int frames, int prefer_coreml, jbv_openvoice_audit_result *out);

/* RHVoice (LGPL-2.1+/GPL-3+). data_dir holds RHVoice's "voices" and
 * "languages" folders. rate and pitch are multipliers (1.0 = normal).
 * Negative return means "not available". */
int jbv_rhvoice_init(const char *data_dir);
int jbv_rhvoice_synth(const char *voice, const char *utf8_text, float rate, float pitch, jbv_audio *out);

/* SVOX Pico (Apache-2.0). data_dir holds the *_ta.bin / *_sg.bin lingware.
 * lang is "en-GB", "en-US", "de-DE", "es-ES", "fr-FR" or "it-IT".
 * rate and pitch are multipliers (1.0 = normal). Output 16 kHz mono.
 * Negative return means "not available". */
int jbv_pico_init(const char *data_dir);
int jbv_pico_synth(const char *lang, const char *utf8_text, float rate, float pitch, jbv_audio *out);

/* Text tricks. Results are malloc'd UTF-8; free with jbv_free(). */
/* Spoonerise adjacent word pairs: "Settings heading" -> "Hettings seading". */
char *jbv_spoonerise(const char *utf8_text);
/* Reverse the letters of every word: "Charlie" -> "eilrahc". */
char *jbv_reverse_words(const char *utf8_text);
/* Reverse a buffer of samples in place. */
void jbv_reverse_samples(short *samples, int count);

void jbv_free(void *p);

const char *jbv_version(void);

#ifdef __cplusplus
}
#endif
#endif
