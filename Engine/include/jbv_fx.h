/* JoyBringer Voices: Voice Studio effects (our own DSP, no third-party code).
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later */
#ifndef JBV_FX_H
#define JBV_FX_H

#ifdef __cplusplus
extern "C" {
#endif

#define JBV_FX_EQ_BANDS 5

/* Reverb rooms. */
enum { JBV_ROOM_OFF = 0, JBV_ROOM_SMALL, JBV_ROOM_BATHROOM, JBV_ROOM_HALL, JBV_ROOM_CAVE,
       JBV_ROOM_STADIUM, JBV_ROOM_CATHEDRAL, JBV_ROOM_COUNT };
/* Filter presets. */
enum { JBV_FILTER_OFF = 0, JBV_FILTER_TELEPHONE, JBV_FILTER_OLD_RADIO, JBV_FILTER_WALKIE,
       JBV_FILTER_MUFFLED, JBV_FILTER_MEGAPHONE, JBV_FILTER_COUNT };

/* User-facing values, exactly as the app's sliders show them. */
typedef struct jbv_fx_params {
    float pitch_semitones;  /* -12 .. 12 */
    float size_percent;     /* -100 .. 100; above 0 = bigger (lower formants) */
    float echo_mix;         /* 0 .. 100 (0 = off) */
    float echo_delay_ms;    /* 50 .. 1000 */
    float echo_feedback;    /* 0 .. 90 */
    int   reverb_room;      /* JBV_ROOM_* */
    float reverb_mix;       /* 0 .. 100 */
    float chorus;           /* 0 .. 100 */
    float flanger;          /* 0 .. 100 */
    float phaser;           /* 0 .. 100 */
    float distortion;       /* 0 .. 100 */
    float ring_hz;          /* 0 (off) .. 600 */
    float ring_mix;         /* 0 .. 100 */
    float crush_bits;       /* 0 (off) or 2 .. 16 */
    float crush_hz;         /* 0 (off) or 1000 .. 22050 */
    int   filter;           /* JBV_FILTER_* */
    float tremolo_hz;       /* 0 (off) .. 15 */
    float tremolo_depth;    /* 0 .. 100 */
    float eq_db[JBV_FX_EQ_BANDS]; /* bass, low mid, mid, presence, treble: -12 .. 12 */
    float volume_db;        /* -12 .. 12 */
} jbv_fx_params;

typedef struct jbv_fx jbv_fx;

void jbv_fx_defaults(jbv_fx_params *p);
/* Clamp every field into its range. */
void jbv_fx_clamp(jbv_fx_params *p);
/* 1 when nothing would change the sound. */
int jbv_fx_is_neutral(const jbv_fx_params *p);

/* Mapping helpers (exposed for tests). */
float jbv_fx_ratio_from_semitones(float semitones);
float jbv_fx_formant_ratio(float size_percent);   /* 1.0 = unchanged, < 1 = lower formants */
float jbv_fx_db_to_gain(float db);
float jbv_fx_eq_band_hz(int band);
const char *jbv_fx_room_name(int room);
const char *jbv_fx_filter_name(int filter);
/* Room settings: decay (RT60, seconds), size multiplier, damping 0..1, pre-delay ms. 0 if valid. */
int jbv_fx_room_info(int room, float *rt60, float *size, float *damp, float *predelay_ms);
/* Rough CPU cost: 1.0 = about 1% of one core in real time at 22.05 kHz. */
float jbv_fx_cost(const jbv_fx_params *p);

/* Pitch and size: whole-chunk, keeps the length. Result is malloc'd (free with jbv_fx_free_buffer).
 * Returns 0 on success. If nothing needs doing, *out is a copy. */
int jbv_fx_shift(const jbv_fx_params *p, const float *in, int n, int sample_rate, float **out, int *out_n);
void jbv_fx_free_buffer(float *buf);

/* Streaming effects (echo, reverb and the rest). Keeps state across calls. */
jbv_fx *jbv_fx_new(const jbv_fx_params *p, int sample_rate);
void jbv_fx_free(jbv_fx *fx);
void jbv_fx_reset(jbv_fx *fx);
void jbv_fx_process(jbv_fx *fx, float *buf, int n);
/* Samples of tail (echo and reverb ring-out) worth rendering after the last chunk, capped at 1.2 s. */
int jbv_fx_tail_samples(const jbv_fx *fx);

/* Recording analysis, for "make a voice from a recording". */
typedef struct jbv_fx_analysis {
    float f0_hz;          /* median pitch of voiced frames, 0 if none */
    float voiced_seconds;
    float total_seconds;
    float centroid_hz;    /* spectral brightness of voiced speech */
    float level_db;       /* RMS of voiced speech, dBFS */
    float band_db[JBV_FX_EQ_BANDS]; /* voiced energy per EQ band, relative to level_db */
} jbv_fx_analysis;

int jbv_fx_analyze(const float *samples, int n, int sample_rate, jbv_fx_analysis *out);
/* Settings that move a base voice toward a target: pitch, size and EQ. Other fields untouched. */
void jbv_fx_match(const jbv_fx_analysis *target, const jbv_fx_analysis *base, jbv_fx_params *p);

#ifdef __cplusplus
}
#endif
#endif
