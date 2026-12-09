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

/* ------------------------------------------------------------ Kokoro IPA */

char *jbv_espeak_ipa(const char *voice, const char *utf8_text)
{
    if (!g_espeak_ready || !utf8_text) return NULL;
    if (espeak_SetVoiceByName(voice ? voice : "en-US") != EE_OK &&
        espeak_SetVoiceByName("en") != EE_OK) return NULL;
    size_t cap = strlen(utf8_text) * 4 + 64, n = 0;
    char *out = (char *)malloc(cap);
    char *piece = (char *)malloc(strlen(utf8_text) + 1);
    if (!out || !piece) { free(out); free(piece); return NULL; }
    out[0] = 0;
    const char *p = utf8_text;
    while (*p) {
        /* one clause: text up to and including , . ! ? ; : */
        size_t len = 0;
        while (p[len] && !strchr(",.!?;:", p[len])) len++;
        char punct = p[len] ? p[len] : 0;
        memcpy(piece, p, len);
        piece[len] = 0;
        p += len + (punct ? 1 : 0);
        const char *src = piece;
        int any = 0;
        while (src) {
            const char *ph = espeak_TextToPhonemes((const void **)&src, espeakCHARS_UTF8, 0x02);
            if (!ph || !*ph) continue;
            size_t pl = strlen(ph);
            if (n + pl + 4 >= cap) {
                cap = (cap + pl) * 2;
                char *g = (char *)realloc(out, cap);
                if (!g) { free(out); free(piece); return NULL; }
                out = g;
            }
            if (any || (n && out[n - 1] != ' ')) out[n++] = ' ';
            memcpy(out + n, ph, pl);
            n += pl;
            any = 1;
        }
        if (punct && n) {
            if (n + 3 >= cap) { cap *= 2; out = (char *)realloc(out, cap); }
            out[n++] = punct;
            out[n++] = ' ';
        }
        out[n] = 0;
    }
    free(piece);
    return out;
}

/* ------------------------------------------------------------ retro crush */

void jbv_retro_crush(short *s, int n, int sample_rate, int target_hz, int bits, int gain_percent)
{
    if (!s || n <= 0) return;
    if (target_hz > 0 && target_hz < sample_rate) {
        double step = (double)sample_rate / (double)target_hz, next = 0.0;
        short held = s[0];
        for (int i = 0; i < n; i++) {
            if ((double)i >= next) { held = s[i]; next += step; }
            s[i] = held;
        }
    }
    int shift = (bits > 0 && bits < 16) ? 16 - bits : 0;
    for (int i = 0; i < n; i++) {
        int v = s[i];
        if (gain_percent > 0 && gain_percent != 100) v = v * gain_percent / 100;
        if (shift) v = ((v + (1 << (shift - 1))) >> shift) << shift;
        s[i] = (short)(v > 32767 ? 32767 : (v < -32768 ? -32768 : v));
    }
}

/* ------------------------------------------------------------ Māori mixing */

#define JBV_MAX_RUNS 256

static int english_voice(const char *voice)
{
    return voice && (voice[0] == 'e' || voice[0] == 'E') && (voice[1] == 'n' || voice[1] == 'N');
}

static void maori_voice_name(const char *voice, char *out, size_t cap)
{
    const char *plus = voice ? strchr(voice, '+') : NULL;
    snprintf(out, cap, "mi-jbv%s", plus ? plus : "");
}

char *jbv_espeak_ipa_mixed(const char *voice, const char *utf8_text, int maori)
{
    if (!maori || !utf8_text) return jbv_espeak_ipa(voice, utf8_text);
    int st[JBV_MAX_RUNS], ln[JBV_MAX_RUNS], mi[JBV_MAX_RUNS];
    int n = jbv_maori_runs(utf8_text, st, ln, mi, JBV_MAX_RUNS);
    size_t cap = strlen(utf8_text) * 4 + 64, used = 0;
    char *out = (char *)malloc(cap);
    if (!out) return NULL;
    out[0] = 0;
    for (int i = 0; i < n; i++) {
        char *piece = (char *)malloc((size_t)ln[i] + 1);
        if (!piece) continue;
        memcpy(piece, utf8_text + st[i], (size_t)ln[i]);
        piece[ln[i]] = 0;
        char *ipa = jbv_espeak_ipa(mi[i] ? "mi-jbv" : voice, piece);
        free(piece);
        if (!ipa) continue;
        size_t pl = strlen(ipa);
        if (used + pl + 2 >= cap) {
            cap = (cap + pl) * 2;
            char *g = (char *)realloc(out, cap);
            if (!g) { free(ipa); break; }
            out = g;
        }
        if (used && out[used - 1] != ' ') out[used++] = ' ';
        memcpy(out + used, ipa, pl);
        used += pl;
        out[used] = 0;
        free(ipa);
    }
    return out;
}

int jbv_espeak_synth_mixed(const char *voice, const char *utf8_text, int rate_wpm, int pitch,
                           int range, int word_gap, int maori, jbv_audio *out)
{
    if (!maori || !english_voice(voice) || !utf8_text)
        return jbv_espeak_synth(voice, utf8_text, rate_wpm, pitch, range, word_gap, out);
    int st[JBV_MAX_RUNS], ln[JBV_MAX_RUNS], mi[JBV_MAX_RUNS];
    int n = jbv_maori_runs(utf8_text, st, ln, mi, JBV_MAX_RUNS);
    if (n <= 1 && (n == 0 || !mi[0]))
        return jbv_espeak_synth(voice, utf8_text, rate_wpm, pitch, range, word_gap, out);
    char mvoice[256];
    maori_voice_name(voice, mvoice, sizeof mvoice);
    jbv_buf all = {0};
    int rate = g_espeak_rate;
    for (int i = 0; i < n; i++) {
        char *piece = (char *)malloc((size_t)ln[i] + 1);
        if (!piece) continue;
        memcpy(piece, utf8_text + st[i], (size_t)ln[i]);
        piece[ln[i]] = 0;
        jbv_audio a;
        int r = jbv_espeak_synth(mi[i] ? mvoice : voice, piece, rate_wpm, pitch, range, word_gap, &a);
        free(piece);
        if (r == 0 && a.count > 0) {
            if (all.n + a.count > all.cap) {
                int c = all.cap ? all.cap : 16384;
                while (c < all.n + a.count) c *= 2;
                short *g = (short *)realloc(all.s, (size_t)c * sizeof(short));
                if (g) { all.s = g; all.cap = c; }
            }
            if (all.n + a.count <= all.cap) {
                memcpy(all.s + all.n, a.samples, (size_t)a.count * sizeof(short));
                all.n += a.count;
            }
            rate = a.sample_rate;
        }
        jbv_audio_free(&a);
    }
    out->samples = all.s;
    out->count = all.n;
    out->sample_rate = rate;
    return all.n > 0 ? 0 : -4;
}
