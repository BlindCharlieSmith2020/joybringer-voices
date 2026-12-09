/* JoyBringer Voices: Voice Studio effects. All DSP here is our own code.
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * Two stages:
 *  1. jbv_fx_shift: pitch and "size" (formant) shifting on a whole sentence. Size is a
 *     windowed-sinc resample; pitch is TD-PSOLA (pitch-synchronous overlap-add) driven by
 *     our own normalised-autocorrelation pitch tracker, which also restores the length.
 *  2. jbv_fx_process: streaming effects with state across sentences (EQ, filter presets,
 *     distortion, bit-crusher, ring modulator, tremolo, chorus, flanger, phaser, echo,
 *     reverb, volume and a soft limiter).
 */
#include "jbv_fx.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static float clampf(float v, float lo, float hi) { return v != v ? lo : (v < lo ? lo : (v > hi ? hi : v)); }
static int clampi(int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); }

/* ------------------------------------------------------------ parameters */

void jbv_fx_defaults(jbv_fx_params *p)
{
    memset(p, 0, sizeof *p);
    p->echo_delay_ms = 300;
    p->echo_feedback = 35;
    p->reverb_mix = 35;
    p->ring_mix = 100;
    p->tremolo_depth = 50;
}

void jbv_fx_clamp(jbv_fx_params *p)
{
    p->pitch_semitones = clampf(p->pitch_semitones, -12, 12);
    p->size_percent = clampf(p->size_percent, -100, 100);
    p->echo_mix = clampf(p->echo_mix, 0, 100);
    p->echo_delay_ms = clampf(p->echo_delay_ms, 50, 1000);
    p->echo_feedback = clampf(p->echo_feedback, 0, 90);
    p->reverb_room = clampi(p->reverb_room, 0, JBV_ROOM_COUNT - 1);
    p->reverb_mix = clampf(p->reverb_mix, 0, 100);
    p->chorus = clampf(p->chorus, 0, 100);
    p->flanger = clampf(p->flanger, 0, 100);
    p->phaser = clampf(p->phaser, 0, 100);
    p->distortion = clampf(p->distortion, 0, 100);
    p->ring_hz = clampf(p->ring_hz, 0, 600);
    p->ring_mix = clampf(p->ring_mix, 0, 100);
    p->crush_bits = p->crush_bits <= 0 ? 0 : clampf(p->crush_bits, 2, 16);
    p->crush_hz = p->crush_hz <= 0 ? 0 : clampf(p->crush_hz, 1000, 22050);
    p->filter = clampi(p->filter, 0, JBV_FILTER_COUNT - 1);
    p->tremolo_hz = clampf(p->tremolo_hz, 0, 15);
    p->tremolo_depth = clampf(p->tremolo_depth, 0, 100);
    for (int i = 0; i < JBV_FX_EQ_BANDS; i++) p->eq_db[i] = clampf(p->eq_db[i], -12, 12);
    p->volume_db = clampf(p->volume_db, -12, 12);
}

static int shift_needed(const jbv_fx_params *p)
{
    return fabsf(p->pitch_semitones) > 0.01f || fabsf(p->size_percent) > 0.5f;
}

static int eq_needed(const jbv_fx_params *p)
{
    for (int i = 0; i < JBV_FX_EQ_BANDS; i++) if (fabsf(p->eq_db[i]) > 0.05f) return 1;
    return 0;
}

int jbv_fx_is_neutral(const jbv_fx_params *p)
{
    return !shift_needed(p) && p->echo_mix <= 0 && (p->reverb_room == 0 || p->reverb_mix <= 0) &&
           p->chorus <= 0 && p->flanger <= 0 && p->phaser <= 0 && p->distortion <= 0 &&
           (p->ring_hz <= 0 || p->ring_mix <= 0) && p->crush_bits <= 0 && p->crush_hz <= 0 &&
           p->filter == 0 && (p->tremolo_hz <= 0 || p->tremolo_depth <= 0) && !eq_needed(p) &&
           fabsf(p->volume_db) < 0.05f;
}

float jbv_fx_ratio_from_semitones(float s) { return powf(2.0f, s / 12.0f); }
float jbv_fx_formant_ratio(float size) { return powf(2.0f, -clampf(size, -100, 100) / 200.0f); }
float jbv_fx_db_to_gain(float db) { return powf(10.0f, db / 20.0f); }

static const float eq_hz[JBV_FX_EQ_BANDS] = {150, 450, 1200, 3000, 6500};
float jbv_fx_eq_band_hz(int band) { return (band >= 0 && band < JBV_FX_EQ_BANDS) ? eq_hz[band] : 0; }

const char *jbv_fx_room_name(int room)
{
    static const char *names[] = {"Off", "Small room", "Bathroom", "Hall", "Cave", "Stadium", "Cathedral"};
    return (room >= 0 && room < JBV_ROOM_COUNT) ? names[room] : "Off";
}

const char *jbv_fx_filter_name(int f)
{
    static const char *names[] = {"Off", "Telephone", "Old radio", "Walkie-talkie", "Muffled, behind a door", "Megaphone"};
    return (f >= 0 && f < JBV_FILTER_COUNT) ? names[f] : "Off";
}

int jbv_fx_room_info(int room, float *rt60, float *size, float *damp, float *predelay_ms)
{
    /*                     rt60  size  damp  predelay */
    static const float t[JBV_ROOM_COUNT][4] = {
        {0, 0, 0, 0},
        {0.35f, 0.6f, 0.30f, 3},     /* small room */
        {0.9f, 0.5f, 0.10f, 2},      /* bathroom: bright, short */
        {1.8f, 1.3f, 0.40f, 20},     /* hall */
        {3.2f, 1.6f, 0.60f, 45},     /* cave: dark and long */
        {4.0f, 2.2f, 0.50f, 120},    /* stadium: huge, late slap */
        {5.5f, 2.0f, 0.35f, 60},     /* cathedral */
    };
    if (room <= 0 || room >= JBV_ROOM_COUNT) return -1;
    if (rt60) *rt60 = t[room][0];
    if (size) *size = t[room][1];
    if (damp) *damp = t[room][2];
    if (predelay_ms) *predelay_ms = t[room][3];
    return 0;
}

float jbv_fx_cost(const jbv_fx_params *p)
{
    float c = 0;
    if (shift_needed(p)) c += 8.0f;
    if (eq_needed(p)) c += 0.6f;
    if (p->filter) c += 0.6f;
    if (p->distortion > 0) c += 0.4f;
    if (p->crush_bits > 0 || p->crush_hz > 0) c += 0.2f;
    if (p->ring_hz > 0 && p->ring_mix > 0) c += 0.4f;
    if (p->tremolo_hz > 0 && p->tremolo_depth > 0) c += 0.3f;
    if (p->chorus > 0) c += 0.8f;
    if (p->flanger > 0) c += 0.5f;
    if (p->phaser > 0) c += 0.7f;
    if (p->echo_mix > 0) c += 0.3f;
    if (p->reverb_room && p->reverb_mix > 0) c += 2.0f;
    return c;
}

/* ------------------------------------------------------------ biquads (RBJ cookbook formulas) */

enum { BQ_LP, BQ_HP, BQ_PEAK, BQ_LSHELF, BQ_HSHELF };
typedef struct { float b0, b1, b2, a1, a2, z1, z2; } bq;

static void bq_set(bq *f, int type, float fs, float f0, float q, float gain_db)
{
    f0 = clampf(f0, 10, fs * 0.45f);
    double A = pow(10.0, gain_db / 40.0), w = 2 * M_PI * f0 / fs, cw = cos(w), sw = sin(w);
    double alpha = sw / (2 * q), b0, b1, b2, a0, a1, a2;
    switch (type) {
    case BQ_LP: b0 = (1 - cw) / 2; b1 = 1 - cw; b2 = b0; a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha; break;
    case BQ_HP: b0 = (1 + cw) / 2; b1 = -(1 + cw); b2 = b0; a0 = 1 + alpha; a1 = -2 * cw; a2 = 1 - alpha; break;
    case BQ_PEAK: b0 = 1 + alpha * A; b1 = -2 * cw; b2 = 1 - alpha * A; a0 = 1 + alpha / A; a1 = -2 * cw; a2 = 1 - alpha / A; break;
    case BQ_LSHELF: {
        double s = 2 * sqrt(A) * alpha;
        b0 = A * ((A + 1) - (A - 1) * cw + s); b1 = 2 * A * ((A - 1) - (A + 1) * cw); b2 = A * ((A + 1) - (A - 1) * cw - s);
        a0 = (A + 1) + (A - 1) * cw + s; a1 = -2 * ((A - 1) + (A + 1) * cw); a2 = (A + 1) + (A - 1) * cw - s; break; }
    default: {
        double s = 2 * sqrt(A) * alpha;
        b0 = A * ((A + 1) + (A - 1) * cw + s); b1 = -2 * A * ((A - 1) + (A + 1) * cw); b2 = A * ((A + 1) + (A - 1) * cw - s);
        a0 = (A + 1) - (A - 1) * cw + s; a1 = 2 * ((A - 1) - (A + 1) * cw); a2 = (A + 1) - (A - 1) * cw - s; break; }
    }
    f->b0 = (float)(b0 / a0); f->b1 = (float)(b1 / a0); f->b2 = (float)(b2 / a0);
    f->a1 = (float)(a1 / a0); f->a2 = (float)(a2 / a0); f->z1 = f->z2 = 0;
}

static inline float bq_run(bq *f, float x)
{
    float y = f->b0 * x + f->z1;
    f->z1 = f->b1 * x - f->a1 * y + f->z2;
    f->z2 = f->b2 * x - f->a2 * y;
    return y;
}

/* ------------------------------------------------------------ delay line */

typedef struct { float *buf; int len, pos; } dline;

static int dl_init(dline *d, int len) { d->len = len < 2 ? 2 : len; d->pos = 0; d->buf = calloc((size_t)d->len, sizeof(float)); return d->buf ? 0 : -1; }
static void dl_free(dline *d) { free(d->buf); d->buf = NULL; }
static void dl_clear(dline *d) { if (d->buf) memset(d->buf, 0, (size_t)d->len * sizeof(float)); d->pos = 0; }
static inline void dl_write(dline *d, float x) { d->buf[d->pos] = x; d->pos = (d->pos + 1) % d->len; }
/* Sample written "delay" samples ago (delay >= 1, fractional allowed). */
static inline float dl_read(const dline *d, float delay)
{
    if (delay < 1) delay = 1;
    if (delay > d->len - 1) delay = (float)(d->len - 1);
    int i = (int)delay; float fr = delay - (float)i;
    int a = d->pos - i; if (a < 0) a += d->len;
    int b = a - 1; if (b < 0) b += d->len;
    return d->buf[a] * (1 - fr) + d->buf[b] * fr;
}

/* ------------------------------------------------------------ streaming effects */

#define NCOMB 8
#define NAP 4
static const float comb_ms[NCOMB] = {29.7f, 37.1f, 41.1f, 43.7f, 31.3f, 47.9f, 53.3f, 35.9f};
static const float ap_ms[NAP] = {5.0f, 1.7f, 6.3f, 3.1f};

struct jbv_fx {
    jbv_fx_params p;
    int sr;
    bq eq[JBV_FX_EQ_BANDS]; int eq_on;
    bq filt[5]; int nfilt; float filt_drive, filt_noise; unsigned rng;
    float dist_g, dist_norm, dist_mix;
    int crush_on; float crush_step, crush_phase, crush_held, crush_q;
    double ring_phase, ring_inc; float ring_mix;
    double trem_phase, trem_inc; float trem_depth;
    dline chorus; double chorus_lfo; float chorus_mix, chorus_depth;
    dline flange; double flange_lfo; float flange_mix, flange_fb, flange_last;
    float ph_z[4], ph_last, ph_mix, ph_a; double ph_lfo; int ph_count;
    dline echo; float echo_delay, echo_mix, echo_fb;
    dline comb[NCOMB]; float comb_fb[NCOMB], comb_store[NCOMB], damp, rv_in_gain;
    dline ap[NAP]; dline pre; float pre_delay, rv_wet, rv_dry; int rv_on;
    float vol;
    int tail;
};

static void setup_filters(jbv_fx *fx)
{
    float fs = (float)fx->sr;
    fx->nfilt = 0; fx->filt_drive = 1; fx->filt_noise = 0;
    switch (fx->p.filter) {
    case JBV_FILTER_TELEPHONE:
        bq_set(&fx->filt[0], BQ_HP, fs, 300, 0.707f, 0); bq_set(&fx->filt[1], BQ_HP, fs, 300, 0.707f, 0);
        bq_set(&fx->filt[2], BQ_LP, fs, 3400, 0.707f, 0); bq_set(&fx->filt[3], BQ_LP, fs, 3400, 0.707f, 0);
        fx->nfilt = 4; fx->filt_drive = 1.5f; break;
    case JBV_FILTER_OLD_RADIO:
        bq_set(&fx->filt[0], BQ_HP, fs, 450, 0.707f, 0); bq_set(&fx->filt[1], BQ_LP, fs, 3000, 0.707f, 0);
        bq_set(&fx->filt[2], BQ_LP, fs, 3000, 0.707f, 0); bq_set(&fx->filt[3], BQ_PEAK, fs, 1500, 1.0f, 6);
        fx->nfilt = 4; fx->filt_drive = 2.5f; fx->filt_noise = 0.004f; break;
    case JBV_FILTER_WALKIE:
        bq_set(&fx->filt[0], BQ_HP, fs, 700, 0.707f, 0); bq_set(&fx->filt[1], BQ_HP, fs, 700, 0.707f, 0);
        bq_set(&fx->filt[2], BQ_LP, fs, 2600, 0.707f, 0); bq_set(&fx->filt[3], BQ_LP, fs, 2600, 0.707f, 0);
        fx->nfilt = 4; fx->filt_drive = 6; fx->filt_noise = 0.01f; break;
    case JBV_FILTER_MUFFLED:
        bq_set(&fx->filt[0], BQ_LP, fs, 600, 0.707f, 0); bq_set(&fx->filt[1], BQ_LP, fs, 600, 0.707f, 0);
        bq_set(&fx->filt[2], BQ_LSHELF, fs, 200, 0.707f, 4);
        fx->nfilt = 3; break;
    case JBV_FILTER_MEGAPHONE:
        bq_set(&fx->filt[0], BQ_HP, fs, 700, 0.707f, 0); bq_set(&fx->filt[1], BQ_LP, fs, 4500, 0.707f, 0);
        bq_set(&fx->filt[2], BQ_PEAK, fs, 2000, 1.0f, 9);
        fx->nfilt = 3; fx->filt_drive = 4; break;
    default: break;
    }
}

jbv_fx *jbv_fx_new(const jbv_fx_params *params, int sample_rate)
{
    jbv_fx *fx = calloc(1, sizeof *fx);
    if (!fx) return NULL;
    fx->p = *params;
    jbv_fx_clamp(&fx->p);
    fx->sr = sample_rate > 0 ? sample_rate : 22050;
    float fs = (float)fx->sr;
    const jbv_fx_params *p = &fx->p;
    fx->rng = 12345u;

    fx->eq_on = eq_needed(p);
    for (int i = 0; i < JBV_FX_EQ_BANDS; i++) {
        int type = i == 0 ? BQ_LSHELF : (i == JBV_FX_EQ_BANDS - 1 ? BQ_HSHELF : BQ_PEAK);
        bq_set(&fx->eq[i], type, fs, eq_hz[i], i == 0 || i == JBV_FX_EQ_BANDS - 1 ? 0.707f : 0.9f, p->eq_db[i]);
    }
    setup_filters(fx);

    fx->dist_mix = p->distortion > 0 ? fminf(1.0f, p->distortion / 40.0f) : 0;
    fx->dist_g = 1.0f + p->distortion * 0.25f;
    fx->dist_norm = 1.0f / tanhf(fx->dist_g);

    fx->crush_on = p->crush_bits > 0 || p->crush_hz > 0;
    fx->crush_step = p->crush_hz > 0 && p->crush_hz < fs ? fs / p->crush_hz : 1.0f;
    fx->crush_q = p->crush_bits > 0 ? powf(2.0f, p->crush_bits - 1) : 0;

    fx->ring_inc = 2 * M_PI * p->ring_hz / fs;
    fx->ring_mix = p->ring_hz > 0 ? p->ring_mix / 100.0f : 0;
    fx->trem_inc = 2 * M_PI * p->tremolo_hz / fs;
    fx->trem_depth = p->tremolo_hz > 0 ? p->tremolo_depth / 100.0f : 0;

    int fail = 0;
    if (p->chorus > 0) {
        fx->chorus_mix = p->chorus / 100.0f;
        fx->chorus_depth = (1.0f + 4.0f * fx->chorus_mix) * fs / 1000.0f;
        fail |= dl_init(&fx->chorus, (int)(0.040f * fs));
    }
    if (p->flanger > 0) {
        fx->flange_mix = p->flanger / 100.0f;
        fx->flange_fb = 0.6f * fx->flange_mix;
        fail |= dl_init(&fx->flange, (int)(0.012f * fs));
    }
    if (p->phaser > 0) fx->ph_mix = p->phaser / 100.0f;
    if (p->echo_mix > 0) {
        fx->echo_delay = p->echo_delay_ms * fs / 1000.0f;
        fx->echo_mix = p->echo_mix / 100.0f * 0.8f;
        fx->echo_fb = p->echo_feedback / 100.0f;
        fail |= dl_init(&fx->echo, (int)fx->echo_delay + 4);
    }
    float rt60 = 0, size = 0, damp = 0, pre = 0;
    if (p->reverb_mix > 0 && jbv_fx_room_info(p->reverb_room, &rt60, &size, &damp, &pre) == 0) {
        fx->rv_on = 1;
        float gsum = 0;
        for (int i = 0; i < NCOMB; i++) {
            float d = comb_ms[i] * size * fs / 1000.0f;
            fail |= dl_init(&fx->comb[i], (int)d + 1);
            fx->comb_fb[i] = powf(10.0f, -3.0f * (d / fs) / rt60);
            gsum += fx->comb_fb[i];
        }
        float g = gsum / NCOMB;
        fx->rv_in_gain = sqrtf(1 - g * g) / sqrtf((float)NCOMB) * 1.4f;
        fx->damp = damp;
        for (int i = 0; i < NAP; i++) fail |= dl_init(&fx->ap[i], (int)(ap_ms[i] * fs / 1000.0f) + 1);
        fx->pre_delay = pre * fs / 1000.0f;
        fail |= dl_init(&fx->pre, (int)fx->pre_delay + 4);
        float m = p->reverb_mix / 100.0f;
        fx->rv_wet = m;
        fx->rv_dry = 1.0f - 0.45f * m;
    }
    if (fail) { jbv_fx_free(fx); return NULL; }
    fx->vol = jbv_fx_db_to_gain(p->volume_db);

    /* Tail: what is still ringing after the last utterance. Capped at 1.2 s so VoiceOver
     * never waits long before its next utterance (the app fades the end). */
    float tail = 0;
    if (p->echo_mix > 0) {
        float repeats = fx->echo_fb > 0.01f ? logf(0.003f) / logf(fx->echo_fb) : 1;
        tail = fmaxf(tail, (repeats + 1) * p->echo_delay_ms / 1000.0f);
    }
    if (fx->rv_on) tail = fmaxf(tail, rt60 * 0.8f + pre / 1000.0f);
    if (p->chorus > 0 || p->flanger > 0) tail = fmaxf(tail, 0.05f);
    if (tail > 1.2f) tail = 1.2f;
    fx->tail = (int)(tail * fs);
    return fx;
}

void jbv_fx_free(jbv_fx *fx)
{
    if (!fx) return;
    dl_free(&fx->chorus); dl_free(&fx->flange); dl_free(&fx->echo); dl_free(&fx->pre);
    for (int i = 0; i < NCOMB; i++) dl_free(&fx->comb[i]);
    for (int i = 0; i < NAP; i++) dl_free(&fx->ap[i]);
    free(fx);
}

void jbv_fx_reset(jbv_fx *fx)
{
    if (!fx) return;
    for (int i = 0; i < JBV_FX_EQ_BANDS; i++) fx->eq[i].z1 = fx->eq[i].z2 = 0;
    for (int i = 0; i < 5; i++) fx->filt[i].z1 = fx->filt[i].z2 = 0;
    dl_clear(&fx->chorus); dl_clear(&fx->flange); dl_clear(&fx->echo); dl_clear(&fx->pre);
    for (int i = 0; i < NCOMB; i++) { dl_clear(&fx->comb[i]); fx->comb_store[i] = 0; }
    for (int i = 0; i < NAP; i++) dl_clear(&fx->ap[i]);
    memset(fx->ph_z, 0, sizeof fx->ph_z);
    fx->ph_last = fx->flange_last = 0;
    fx->ring_phase = fx->trem_phase = fx->chorus_lfo = fx->flange_lfo = fx->ph_lfo = 0;
    fx->crush_phase = 0; fx->crush_held = 0; fx->ph_count = 0;
}

int jbv_fx_tail_samples(const jbv_fx *fx) { return fx ? fx->tail : 0; }

static inline float soft_limit(float x)
{
    float a = fabsf(x);
    if (a <= 0.8f) return x;
    float y = 0.8f + 0.2f * tanhf((a - 0.8f) / 0.2f);
    return x < 0 ? -y : y;
}

void jbv_fx_process(jbv_fx *fx, float *buf, int n)
{
    if (!fx || !buf) return;
    const float fs = (float)fx->sr;
    for (int i = 0; i < n; i++) {
        float x = buf[i];
        if (x != x) x = 0;
        if (fx->eq_on) for (int b = 0; b < JBV_FX_EQ_BANDS; b++) x = bq_run(&fx->eq[b], x);
        if (fx->nfilt) {
            for (int b = 0; b < fx->nfilt; b++) x = bq_run(&fx->filt[b], x);
            if (fx->filt_drive > 1) x = tanhf(fx->filt_drive * x) / tanhf(fx->filt_drive);
            if (fx->filt_noise > 0) {
                fx->rng = fx->rng * 1664525u + 1013904223u;
                x += fx->filt_noise * ((float)(fx->rng >> 8) / 8388608.0f - 1.0f);
            }
        }
        if (fx->dist_mix > 0) x = x * (1 - fx->dist_mix) + fx->dist_mix * tanhf(fx->dist_g * x) * fx->dist_norm;
        if (fx->crush_on) {
            fx->crush_phase += 1.0f;
            if (fx->crush_phase >= fx->crush_step) { fx->crush_phase -= fx->crush_step; fx->crush_held = x; }
            else if (fx->crush_step <= 1.0f) fx->crush_held = x;
            x = fx->crush_held;
            if (fx->crush_q > 0) x = roundf(x * fx->crush_q) / fx->crush_q;
        }
        if (fx->ring_mix > 0) {
            x = x * (1 - fx->ring_mix) + x * (float)sin(fx->ring_phase) * fx->ring_mix * 1.3f;
            fx->ring_phase += fx->ring_inc; if (fx->ring_phase > 2 * M_PI) fx->ring_phase -= 2 * M_PI;
        }
        if (fx->trem_depth > 0) {
            x *= 1 - fx->trem_depth * (0.5f + 0.5f * (float)sin(fx->trem_phase));
            fx->trem_phase += fx->trem_inc; if (fx->trem_phase > 2 * M_PI) fx->trem_phase -= 2 * M_PI;
        }
        if (fx->chorus_mix > 0) {
            dl_write(&fx->chorus, x);
            float base = 0.012f * fs;
            float d1 = base + fx->chorus_depth * (0.5f + 0.5f * (float)sin(fx->chorus_lfo));
            float d2 = base + fx->chorus_depth * (0.5f + 0.5f * (float)sin(fx->chorus_lfo * 1.5 + 2.1));
            fx->chorus_lfo += 2 * M_PI * 0.6 / fs; if (fx->chorus_lfo > 4 * M_PI) fx->chorus_lfo -= 4 * M_PI;
            float wet = 0.5f * (dl_read(&fx->chorus, d1) + dl_read(&fx->chorus, d2));
            x = x * (1 - 0.3f * fx->chorus_mix) + wet * 0.7f * fx->chorus_mix;
        }
        if (fx->flange_mix > 0) {
            float d = (0.0005f + 0.0045f * (0.5f + 0.5f * (float)sin(fx->flange_lfo))) * fs;
            fx->flange_lfo += 2 * M_PI * 0.2 / fs; if (fx->flange_lfo > 2 * M_PI) fx->flange_lfo -= 2 * M_PI;
            float del = dl_read(&fx->flange, d);
            dl_write(&fx->flange, x + fx->flange_fb * del);
            x = (x + del * 0.7f * fx->flange_mix) / (1 + 0.7f * fx->flange_mix);
        }
        if (fx->ph_mix > 0) {
            if ((fx->ph_count++ & 31) == 0) {
                float lfo = 0.5f + 0.5f * (float)sin(fx->ph_lfo);
                float f = 300.0f * powf(2000.0f / 300.0f, lfo);
                float t = tanf((float)M_PI * f / fs);
                fx->ph_a = (t - 1) / (t + 1);
                fx->ph_lfo += 2 * M_PI * 0.4 * 32 / fs; if (fx->ph_lfo > 2 * M_PI) fx->ph_lfo -= 2 * M_PI;
            }
            float y = x + 0.5f * fx->ph_mix * fx->ph_last;
            for (int s = 0; s < 4; s++) {
                float o = fx->ph_a * y + fx->ph_z[s];
                fx->ph_z[s] = y - fx->ph_a * o;
                y = o;
            }
            fx->ph_last = y;
            x = (x + y * fx->ph_mix) / (1 + 0.5f * fx->ph_mix);
        }
        if (fx->echo_mix > 0) {
            float d = dl_read(&fx->echo, fx->echo_delay);
            dl_write(&fx->echo, x + fx->echo_fb * d);
            x = x + fx->echo_mix * d;
        }
        if (fx->rv_on) {
            dl_write(&fx->pre, x);
            float in = dl_read(&fx->pre, fx->pre_delay < 1 ? 1 : fx->pre_delay) * fx->rv_in_gain;
            float acc = 0;
            for (int c = 0; c < NCOMB; c++) {
                dline *d = &fx->comb[c];
                float o = d->buf[d->pos];   /* oldest sample = full delay */
                fx->comb_store[c] = o * (1 - fx->damp) + fx->comb_store[c] * fx->damp;
                dl_write(d, in + fx->comb_store[c] * fx->comb_fb[c]);
                acc += o;
            }
            for (int a = 0; a < NAP; a++) {
                dline *d = &fx->ap[a];
                float bo = d->buf[d->pos];
                float o = -0.6f * acc + bo;
                dl_write(d, acc + 0.6f * bo);
                acc = o;
            }
            x = x * fx->rv_dry + acc * fx->rv_wet;
        }
        x *= fx->vol;
        buf[i] = soft_limit(x);
    }
}

/* ------------------------------------------------------------ pitch tracking */

/* Period (in samples) per hop-sized frame; 0 = unvoiced. Normalised autocorrelation. */
static float *track_periods(const float *x, int n, int sr, int hop, int *nframes)
{
    int nf = n / hop + 1;
    float *per = calloc((size_t)nf, sizeof(float));
    if (!per) return NULL;
    int minLag = sr / 500, maxLag = sr / 60, W = maxLag;
    float peak = 0;
    for (int i = 0; i < n; i++) peak = fmaxf(peak, fabsf(x[i]));
    float gate = fmaxf(0.003f, peak * 0.03f);
    for (int f = 0; f < nf; f++) {
        int s = f * hop - W / 2;
        if (s < 0) s = 0;
        if (s + W + maxLag >= n) continue;
        const float *a = x + s;
        double ea = 0;
        for (int i = 0; i < W; i++) ea += a[i] * a[i];
        if (sqrt(ea / W) < gate) continue;
        double best = 0; int bestLag = 0;
        double eb = 0;
        for (int i = 0; i < W; i++) eb += (double)a[i + minLag] * a[i + minLag];
        /* store values to pick the shortest strong peak (avoids octave-down errors) */
        float nccf[1024];
        int span = maxLag - minLag + 1; if (span > 1024) span = 1024;
        for (int k = 0; k < span; k++) {
            int lag = minLag + k;
            const float *b = a + lag;
            double xy = 0;
            for (int i = 0; i < W; i++) xy += (double)a[i] * b[i];
            double v = (ea > 0 && eb > 0) ? xy / sqrt(ea * eb) : 0;
            nccf[k] = (float)v;
            if (v > best) { best = v; bestLag = lag; }
            eb += (double)b[W] * b[W] - (double)b[0] * b[0];
            if (eb < 0) eb = 0;
        }
        if (best < 0.5) continue;
        for (int k = 1; k + 1 < span; k++) {
            if (nccf[k] >= 0.88 * best && nccf[k] >= nccf[k - 1] && nccf[k] >= nccf[k + 1]) { bestLag = minLag + k; break; }
        }
        per[f] = (float)bestLag;
    }
    /* 3-frame median to remove single-frame jumps */
    float *sm = malloc((size_t)nf * sizeof(float));
    if (sm) {
        for (int f = 0; f < nf; f++) {
            float a = per[f > 0 ? f - 1 : f], b = per[f], c = per[f + 1 < nf ? f + 1 : f];
            if (b == 0) { sm[f] = 0; continue; }
            float lo = fminf(a, fminf(b, c)), hi = fmaxf(a, fmaxf(b, c));
            sm[f] = a + b + c - lo - hi;
            if (sm[f] == 0) sm[f] = b;
        }
        memcpy(per, sm, (size_t)nf * sizeof(float));
        free(sm);
    }
    *nframes = nf;
    return per;
}

/* ------------------------------------------------------------ resampling (windowed sinc) */

/* out[j] = x(j * ratio); length n / ratio. */
static float *resample_ratio(const float *x, int n, double ratio, int *outn)
{
    int m = (int)((double)n / ratio);
    if (m < 1) m = 1;
    float *y = calloc((size_t)m, sizeof(float));
    if (!y) return NULL;
    double fc = ratio > 1 ? 0.92 / ratio : 0.92;
    int half = (int)ceil(8.0 / fc);
    for (int j = 0; j < m; j++) {
        double t = j * ratio;
        int i0 = (int)floor(t);
        double acc = 0, ws = 0;
        for (int k = i0 - half + 1; k <= i0 + half; k++) {
            if (k < 0 || k >= n) continue;
            double d = t - k;
            double arg = M_PI * d * fc;
            double s = fabs(arg) < 1e-9 ? 1.0 : sin(arg) / arg;
            double w = 0.5 + 0.5 * cos(M_PI * d / half);
            double c = s * w;
            acc += x[k] * c; ws += c;
        }
        y[j] = ws > 1e-6 ? (float)(acc / ws) : 0;
    }
    *outn = m;
    return y;
}

/* ------------------------------------------------------------ TD-PSOLA */

static float *psola(const float *x, int n, int sr, double pitch, int outn)
{
    float *y = calloc((size_t)outn, sizeof(float));
    float *ws = calloc((size_t)outn, sizeof(float));
    if (!y || !ws) { free(y); free(ws); return NULL; }
    int hop = sr / 100, nf = 0;
    float *per = track_periods(x, n, sr, hop, &nf);
    if (!per) { free(y); free(ws); return NULL; }
    float uv = sr * 0.01f;

    /* analysis marks */
    int cap = n / (sr / 500) + 16;
    int *mk = malloc((size_t)cap * sizeof(int));
    float *mp = malloc((size_t)cap * sizeof(float));
    char *mv = malloc((size_t)cap);
    int nm = 0;
    if (!mk || !mp || !mv) { free(mk); free(mp); free(mv); free(per); free(y); free(ws); return NULL; }
    int pos = 0;
    while (pos < n && nm < cap) {
        int f = clampi(pos / hop, 0, nf - 1);
        float T = per[f] > 0 ? per[f] : uv;
        int voiced = per[f] > 0;
        int m = pos;
        if (voiced && nm > 0) {
            int c = (int)(mk[nm - 1] + T), r = (int)(T / 5);
            int best = c; float bv = -1e9f;
            for (int i = c - r; i <= c + r; i++) if (i > mk[nm - 1] + T / 2 && i < n && x[i] > bv) { bv = x[i]; best = i; }
            m = best;
        }
        mk[nm] = m; mp[nm] = T; mv[nm] = (char)voiced; nm++;
        int next = (int)(m + T);
        pos = next > m ? next : m + 1;
    }

    double tf = (double)outn / (double)n;  /* time factor */
    double ts = 0;
    int k = 0;
    while (ts < outn && nm > 0) {
        double ta = ts / tf;
        while (k + 1 < nm && fabs(mk[k + 1] - ta) <= fabs(mk[k] - ta)) k++;
        float T = mp[k];
        float Ts = mv[k] ? (float)(T / pitch) : T;
        if (Ts < 8) Ts = 8;
        int L = (int)fmaxf(T, Ts);
        int src = mk[k], dst = (int)lround(ts);
        for (int i = -L + 1; i < L; i++) {
            int s = src + i, d = dst + i;
            if (s < 0 || s >= n || d < 0 || d >= outn) continue;
            float w = 0.5f + 0.5f * cosf((float)M_PI * i / L);
            y[d] += w * x[s];
            ws[d] += w;
        }
        ts += Ts;
    }
    for (int i = 0; i < outn; i++) y[i] = ws[i] > 1e-4f ? y[i] / ws[i] : 0;
    free(mk); free(mp); free(mv); free(per); free(ws);
    return y;
}

int jbv_fx_shift(const jbv_fx_params *params, const float *in, int n, int sr, float **out, int *out_n)
{
    if (!out || !out_n) return -1;
    *out = NULL; *out_n = 0;
    if (!in || n <= 0) return -1;
    jbv_fx_params p = *params;
    jbv_fx_clamp(&p);
    if (!shift_needed(&p)) {
        float *c = malloc((size_t)n * sizeof(float));
        if (!c) return -1;
        memcpy(c, in, (size_t)n * sizeof(float));
        *out = c; *out_n = n;
        return 0;
    }
    double P = jbv_fx_ratio_from_semitones(p.pitch_semitones);
    double F = jbv_fx_formant_ratio(p.size_percent);
    const float *src = in; int sn = n;
    float *tmp = NULL;
    if (fabs(F - 1.0) > 1e-3) {
        /* Reading F times faster moves formants (and pitch) by F; PSOLA then sets the pitch and length. */
        tmp = resample_ratio(in, n, F, &sn);
        if (!tmp) return -1;
        src = tmp;
    }
    double pitch = P / (src == in ? 1.0 : F);
    float *y = psola(src, sn, sr, pitch, n);
    free(tmp);
    if (!y) return -1;
    *out = y; *out_n = n;
    return 0;
}

void jbv_fx_free_buffer(float *buf) { free(buf); }

/* ------------------------------------------------------------ analysis */

static void fft(float *re, float *im, int n)
{
    for (int i = 1, j = 0; i < n; i++) {
        int bit = n >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) { float t = re[i]; re[i] = re[j]; re[j] = t; t = im[i]; im[i] = im[j]; im[j] = t; }
    }
    for (int len = 2; len <= n; len <<= 1) {
        double ang = -2 * M_PI / len;
        float wr = (float)cos(ang), wi = (float)sin(ang);
        for (int i = 0; i < n; i += len) {
            float cr = 1, ci = 0;
            for (int j = 0; j < len / 2; j++) {
                float ur = re[i + j], ui = im[i + j];
                float vr = re[i + j + len / 2] * cr - im[i + j + len / 2] * ci;
                float vi = re[i + j + len / 2] * ci + im[i + j + len / 2] * cr;
                re[i + j] = ur + vr; im[i + j] = ui + vi;
                re[i + j + len / 2] = ur - vr; im[i + j + len / 2] = ui - vi;
                float nr = cr * wr - ci * wi; ci = cr * wi + ci * wr; cr = nr;
            }
        }
    }
}

static int cmpf(const void *a, const void *b) { float x = *(const float *)a, y = *(const float *)b; return (x > y) - (x < y); }

int jbv_fx_analyze(const float *x, int n, int sr, jbv_fx_analysis *out)
{
    if (!out) return -1;
    memset(out, 0, sizeof *out);
    if (!x || n <= 0 || sr <= 0) return -1;
    out->total_seconds = (float)n / sr;
    int hop = sr / 100, nf = 0;
    float *per = track_periods(x, n, sr, hop, &nf);
    if (!per) return -1;
    float *f0s = malloc((size_t)nf * sizeof(float));
    int nv = 0;
    enum { N = 1024 };
    float re[N], im[N];
    double band[JBV_FX_EQ_BANDS] = {0}, total = 0, cnum = 0, cden = 0, e2 = 0; long ecount = 0;
    double edges[JBV_FX_EQ_BANDS + 1] = {0, 250, 700, 2000, 5000, sr / 2.0};
    int specFrames = 0;
    for (int f = 0; f < nf && f0s; f++) {
        if (per[f] <= 0) continue;
        f0s[nv++] = (float)sr / per[f];
        int c = f * hop;
        for (int i = c - hop / 2; i < c + hop / 2; i++) if (i >= 0 && i < n) { e2 += (double)x[i] * x[i]; ecount++; }
        if ((f & 1) || c - N / 2 < 0 || c + N / 2 > n) continue;   /* every other voiced frame */
        for (int i = 0; i < N; i++) {
            float w = 0.5f - 0.5f * cosf(2 * (float)M_PI * i / (N - 1));
            re[i] = x[c - N / 2 + i] * w; im[i] = 0;
        }
        fft(re, im, N);
        for (int b = 1; b < N / 2; b++) {
            double hz = (double)b * sr / N, pw = (double)re[b] * re[b] + (double)im[b] * im[b];
            total += pw;
            for (int k = 0; k < JBV_FX_EQ_BANDS; k++) if (hz >= edges[k] && hz < edges[k + 1]) { band[k] += pw; break; }
            if (hz >= 80 && hz <= 5000) { cnum += hz * pw; cden += pw; }
        }
        specFrames++;
    }
    if (nv > 0) {
        qsort(f0s, (size_t)nv, sizeof(float), cmpf);
        out->f0_hz = f0s[nv / 2];
    }
    out->voiced_seconds = nv * (float)hop / sr;
    out->level_db = ecount > 0 ? 10.0f * log10f((float)(e2 / ecount) + 1e-12f) : -120;
    out->centroid_hz = cden > 0 ? (float)(cnum / cden) : 0;
    for (int k = 0; k < JBV_FX_EQ_BANDS; k++)
        out->band_db[k] = (total > 0 && specFrames > 0) ? 10.0f * log10f((float)(band[k] / total) + 1e-9f) : 0;
    free(f0s); free(per);
    return nv > 0 ? 0 : -2;
}

void jbv_fx_match(const jbv_fx_analysis *t, const jbv_fx_analysis *b, jbv_fx_params *p)
{
    if (!t || !b || !p) return;
    if (t->f0_hz > 0 && b->f0_hz > 0)
        p->pitch_semitones = clampf(12.0f * log2f(t->f0_hz / b->f0_hz), -12, 12);
    if (t->centroid_hz > 0 && b->centroid_hz > 0) {
        /* Part of a brightness difference comes from pitch, which is already matched. Half of
         * what is left is treated as vocal-tract size; the EQ takes the rest. */
        float pitch_ratio = (t->f0_hz > 0 && b->f0_hz > 0) ? t->f0_hz / b->f0_hz : 1.0f;
        float fr = powf((t->centroid_hz / b->centroid_hz) / powf(pitch_ratio, 0.5f), 0.5f);
        p->size_percent = clampf(-200.0f * log2f(fr), -40, 40);
    }
    for (int k = 0; k < JBV_FX_EQ_BANDS; k++)
        p->eq_db[k] = clampf(0.6f * (t->band_db[k] - b->band_db[k]), -8, 8);
    p->eq_db[JBV_FX_EQ_BANDS - 1] = clampf(p->eq_db[JBV_FX_EQ_BANDS - 1], -8, 4); /* don't boost hiss */
}
