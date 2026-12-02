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

/* RHVoice (LGPL-2.1+/GPL-3+). data_dir holds RHVoice's "voices" and
 * "languages" folders. rate and pitch are multipliers (1.0 = normal).
 * Negative return means "not available". */
int jbv_rhvoice_init(const char *data_dir);
int jbv_rhvoice_synth(const char *voice, const char *utf8_text, float rate, float pitch, jbv_audio *out);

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
