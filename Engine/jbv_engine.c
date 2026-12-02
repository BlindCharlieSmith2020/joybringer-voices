/*
 * JoyBringer Voices engine wrapper.
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * This file links against eSpeak NG (GPL-3.0-or-later) and Flite (BSD-style),
 * so the combined program is distributed under GPL-3.0-or-later.
 */
#include "jbv_engine.h"

#include <stdlib.h>
#include <string.h>

#include <espeak-ng/speak_lib.h>
#include "flite.h"

/* ---------------------------------------------------------------- buffers */

typedef struct {
    short *s;
    int n;
    int cap;
} jbv_buf;

static int buf_append(jbv_buf *b, const short *src, int n)
{
    if (n <= 0) return 0;
    if (b->n + n > b->cap) {
        int cap = b->cap ? b->cap : 16384;
        while (cap < b->n + n) cap *= 2;
        short *p = (short *)realloc(b->s, (size_t)cap * sizeof(short));
        if (!p) return -1;
        b->s = p;
        b->cap = cap;
    }
    memcpy(b->s + b->n, src, (size_t)n * sizeof(short));
    b->n += n;
    return 0;
}

void jbv_audio_free(jbv_audio *a)
{
    if (!a) return;
    free(a->samples);
    a->samples = NULL;
    a->count = 0;
}

void jbv_free(void *p) { free(p); }

const char *jbv_version(void) { return "JoyBringer Voices engine 1.0.0"; }

/* ----------------------------------------------------------------- eSpeak */

static int g_espeak_ready = 0;
static int g_espeak_rate = 22050;
static jbv_buf *g_espeak_target = NULL;

static int espeak_cb(short *wav, int numsamples, espeak_EVENT *events)
{
    (void)events;
    if (wav && numsamples > 0 && g_espeak_target)
        buf_append(g_espeak_target, wav, numsamples);
    return 0;
}

int jbv_espeak_init(const char *data_parent)
{
    if (g_espeak_ready) return 0;
    int rate = espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, data_parent,
                                 espeakINITIALIZE_DONT_EXIT);
    if (rate <= 0) return -1;
    g_espeak_rate = rate;
    espeak_SetSynthCallback(espeak_cb);
    g_espeak_ready = 1;
    return 0;
}

static int clampi(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }

int jbv_espeak_synth(const char *voice, const char *utf8_text,
                     int rate_wpm, int pitch, int range, int word_gap,
                     jbv_audio *out)
{
    if (!out) return -1;
    out->samples = NULL;
    out->count = 0;
    out->sample_rate = g_espeak_rate;
    if (!g_espeak_ready) return -2;
    if (!utf8_text) utf8_text = "";

    if (espeak_SetVoiceByName(voice) != EE_OK) {
        /* Fall back to plain English so speech never goes silent. */
        if (espeak_SetVoiceByName("en") != EE_OK) return -3;
    }
    espeak_SetParameter(espeakRATE, clampi(rate_wpm, 80, 450), 0);
    espeak_SetParameter(espeakPITCH, clampi(pitch, 0, 100), 0);
    espeak_SetParameter(espeakRANGE, clampi(range, 0, 100), 0);
    espeak_SetParameter(espeakWORDGAP, clampi(word_gap, 0, 100), 0);
    espeak_SetParameter(espeakVOLUME, 100, 0);

    jbv_buf b = {0};
    g_espeak_target = &b;
    espeak_ERROR err = espeak_Synth(utf8_text, strlen(utf8_text) + 1, 0, POS_CHARACTER,
                                    0, espeakCHARS_UTF8, NULL, NULL);
    espeak_Synchronize();
    g_espeak_target = NULL;
    if (err != EE_OK) {
        free(b.s);
        return -4;
    }
    out->samples = b.s;
    out->count = b.n;
    return 0;
}

/* ------------------------------------------------------------------ Flite */

cst_voice *register_cmu_us_kal(const char *voxdir);
cst_voice *register_cmu_us_kal16(const char *voxdir);
cst_voice *register_cmu_us_awb(const char *voxdir);
cst_voice *register_cmu_us_rms(const char *voxdir);
cst_voice *register_cmu_us_slt(const char *voxdir);

typedef struct {
    const char *name;
    cst_voice *(*reg)(const char *);
    cst_voice *voice;
    float base_f0;
} jbv_flite_voice;

static jbv_flite_voice g_flite[] = {
    {"kal", register_cmu_us_kal, NULL, 0},
    {"kal16", register_cmu_us_kal16, NULL, 0},
    {"awb", register_cmu_us_awb, NULL, 0},
    {"rms", register_cmu_us_rms, NULL, 0},
    {"slt", register_cmu_us_slt, NULL, 0},
};
static int g_flite_ready = 0;

int jbv_flite_synth(const char *voice, const char *utf8_text,
                    float rate_mult, float pitch_mult, jbv_audio *out)
{
    if (!out) return -1;
    out->samples = NULL;
    out->count = 0;
    out->sample_rate = 16000;
    if (!g_flite_ready) {
        flite_init();
        g_flite_ready = 1;
    }
    jbv_flite_voice *fv = NULL;
    for (size_t i = 0; i < sizeof(g_flite) / sizeof(g_flite[0]); i++)
        if (voice && strcmp(voice, g_flite[i].name) == 0) fv = &g_flite[i];
    if (!fv) fv = &g_flite[1];
    if (!fv->voice) {
        fv->voice = fv->reg(NULL);
        if (!fv->voice) return -2;
        fv->base_f0 = get_param_float(fv->voice->features, "int_f0_target_mean", 100.0f);
    }
    if (rate_mult < 0.25f) rate_mult = 0.25f;
    if (rate_mult > 4.0f) rate_mult = 4.0f;
    if (pitch_mult < 0.5f) pitch_mult = 0.5f;
    if (pitch_mult > 2.0f) pitch_mult = 2.0f;
    feat_set_float(fv->voice->features, "duration_stretch", 1.0f / rate_mult);
    feat_set_float(fv->voice->features, "int_f0_target_mean", fv->base_f0 * pitch_mult);

    cst_wave *w = flite_text_to_wave(utf8_text ? utf8_text : "", fv->voice);
    if (!w) return -3;
    int n = cst_wave_num_samples(w);
    out->sample_rate = cst_wave_sample_rate(w);
    if (n > 0) {
        out->samples = (short *)malloc((size_t)n * sizeof(short));
        if (!out->samples) {
            delete_wave(w);
            return -4;
        }
        memcpy(out->samples, cst_wave_samples(w), (size_t)n * sizeof(short));
        out->count = n;
    }
    delete_wave(w);
    return 0;
}

void jbv_reverse_samples(short *s, int n)
{
    if (!s) return;
    for (int i = 0, j = n - 1; i < j; i++, j--) {
        short t = s[i];
        s[i] = s[j];
        s[j] = t;
    }
}
