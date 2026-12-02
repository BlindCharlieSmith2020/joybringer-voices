/*
 * RHVoice bridge. Calls RHVoice's public C API (RHVoice.h).
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * Built without RHVoice unless JBV_HAVE_RHVOICE is defined; then every call
 * reports "not available" and the app falls back to another voice.
 */
#include "jbv_engine.h"

#ifndef JBV_HAVE_RHVOICE
int jbv_rhvoice_init(const char *data_dir) { (void)data_dir; return -1; }
int jbv_rhvoice_synth(const char *voice, const char *text, float rate, float pitch, jbv_audio *out)
{
    (void)voice; (void)text; (void)rate; (void)pitch;
    if (out) { out->samples = 0; out->count = 0; out->sample_rate = 24000; }
    return -1;
}
#else

#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include "RHVoice.h"

typedef struct {
    short *s;
    int n, cap, rate;
} sink_t;

static RHVoice_tts_engine g_engine;
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

static int cb_rate(int rate, void *u) { ((sink_t *)u)->rate = rate; return 1; }

static int cb_play(const short *samples, unsigned int count, void *u)
{
    sink_t *k = (sink_t *)u;
    if (k->n + (int)count > k->cap) {
        int cap = k->cap ? k->cap : 32768;
        while (cap < k->n + (int)count) cap *= 2;
        short *p = (short *)realloc(k->s, (size_t)cap * sizeof(short));
        if (!p) return 0;
        k->s = p; k->cap = cap;
    }
    memcpy(k->s + k->n, samples, count * sizeof(short));
    k->n += (int)count;
    return 1;
}

int jbv_rhvoice_init(const char *data_dir)
{
    pthread_mutex_lock(&g_lock);
    if (!g_engine) {
        RHVoice_init_params p;
        memset(&p, 0, sizeof p);
        p.data_path = data_dir;
        p.config_path = data_dir;
        p.callbacks.set_sample_rate = cb_rate;
        p.callbacks.play_speech = cb_play;
        g_engine = RHVoice_new_tts_engine(&p);
    }
    int ok = g_engine != NULL;
    pthread_mutex_unlock(&g_lock);
    return ok ? 0 : -1;
}

int jbv_rhvoice_synth(const char *voice, const char *text, float rate, float pitch, jbv_audio *out)
{
    if (!out) return -1;
    out->samples = NULL; out->count = 0; out->sample_rate = 24000;
    if (!g_engine || !voice || !text) return -1;
    sink_t k = {0};
    pthread_mutex_lock(&g_lock);
    RHVoice_synth_params sp;
    memset(&sp, 0, sizeof sp);
    sp.voice_profile = voice;
    sp.relative_rate = rate < 0.3f ? 0.3 : (rate > 3.0f ? 3.0 : rate);
    sp.relative_pitch = pitch < 0.5f ? 0.5 : (pitch > 2.0f ? 2.0 : pitch);
    sp.relative_volume = 1.0;
    sp.punctuation_mode = RHVoice_punctuation_default;
    sp.capitals_mode = RHVoice_capitals_default;
    RHVoice_message m = RHVoice_new_message(g_engine, text, (unsigned int)strlen(text),
                                            RHVoice_message_text, &sp, &k);
    int rc = -2;
    if (m) {
        rc = RHVoice_speak(m) ? 0 : -3;
        RHVoice_delete_message(m);
    }
    pthread_mutex_unlock(&g_lock);
    if (rc == 0 && k.n > 0) {
        out->samples = k.s;
        out->count = k.n;
        out->sample_rate = k.rate > 0 ? k.rate : 24000;
        return 0;
    }
    free(k.s);
    return rc == 0 ? -4 : rc;
}
#endif
