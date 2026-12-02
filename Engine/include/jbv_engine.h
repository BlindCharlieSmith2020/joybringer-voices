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
