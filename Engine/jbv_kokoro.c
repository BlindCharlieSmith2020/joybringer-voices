/*
 * Kokoro-82M (Apache-2.0) on-device inference through ONNX Runtime's C API.
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * Built only when JBV_HAVE_ORT is defined; otherwise the functions report
 * "not available" and the app falls back to other voices.
 */
#include "jbv_engine.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef JBV_HAVE_ORT

int jbv_kokoro_init(const char *model_path, const char *voices_dir) { (void)model_path; (void)voices_dir; return -1; }
int jbv_kokoro_synth(const char *voice, const char *ipa, float speed, jbv_audio *out)
{
    (void)voice; (void)ipa; (void)speed;
    if (out) { out->samples = NULL; out->count = 0; out->sample_rate = 24000; }
    return -1;
}
void jbv_kokoro_unload(void) {}

#else

#include <pthread.h>
#include "onnxruntime_c_api.h"
#include "jbv_kokoro_vocab.h"

#define KOKORO_MAX_TOKENS 510
#define KOKORO_STYLE_DIM 256

static const OrtApi *g_api;
static OrtEnv *g_env;
static OrtSession *g_sess;
static OrtMemoryInfo *g_mem;
static char g_model[1024];
static char g_voices[1024];
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

static int check(OrtStatus *st)
{
    if (!st) return 0;
    fprintf(stderr, "kokoro: %s\n", g_api->GetErrorMessage(st));
    g_api->ReleaseStatus(st);
    return -1;
}

int jbv_kokoro_init(const char *model_path, const char *voices_dir)
{
    if (!model_path || !voices_dir) return -1;
    pthread_mutex_lock(&g_lock);
    snprintf(g_model, sizeof g_model, "%s", model_path);
    snprintf(g_voices, sizeof g_voices, "%s", voices_dir);
    pthread_mutex_unlock(&g_lock);
    return 0;
}

/* Create the session on first use; caller holds g_lock. */
static int ensure_session(void)
{
    if (g_sess) return 0;
    if (!g_model[0]) return -1;
    g_api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!g_api) return -2;
    if (!g_env && check(g_api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "jbv", &g_env))) return -3;
    OrtSessionOptions *opts = NULL;
    if (check(g_api->CreateSessionOptions(&opts))) return -4;
    g_api->SetIntraOpNumThreads(opts, 2);
    g_api->SetInterOpNumThreads(opts, 1);
    g_api->SetSessionGraphOptimizationLevel(opts, ORT_ENABLE_BASIC);
    /* Keep memory low: no arena, no memory pattern planning. */
    g_api->DisableCpuMemArena(opts);
    g_api->DisableMemPattern(opts);
    int r = check(g_api->CreateSession(g_env, g_model, opts, &g_sess));
    g_api->ReleaseSessionOptions(opts);
    if (r) { g_sess = NULL; return -5; }
    if (!g_mem && check(g_api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &g_mem))) return -6;
    return 0;
}

void jbv_kokoro_unload(void)
{
    pthread_mutex_lock(&g_lock);
    if (g_api) {
        if (g_sess) g_api->ReleaseSession(g_sess);
        if (g_mem) g_api->ReleaseMemoryInfo(g_mem);
        if (g_env) g_api->ReleaseEnv(g_env);
    }
    g_sess = NULL; g_mem = NULL; g_env = NULL;
    pthread_mutex_unlock(&g_lock);
}

static int vocab_lookup(unsigned cp)
{
    int lo = 0, hi = (int)(sizeof jbv_kokoro_vocab / sizeof jbv_kokoro_vocab[0]) - 1;
    while (lo <= hi) {
        int mid = (lo + hi) / 2;
        if (jbv_kokoro_vocab[mid].cp == cp) return jbv_kokoro_vocab[mid].id;
        if (jbv_kokoro_vocab[mid].cp < cp) lo = mid + 1; else hi = mid - 1;
    }
    return -1;
}

static int tokenize(const char *s, int64_t *ids, int max)
{
    int n = 0;
    const unsigned char *p = (const unsigned char *)s;
    while (*p && n < max) {
        unsigned cp; int len;
        if (*p < 0x80) { cp = *p; len = 1; }
        else if ((*p & 0xE0) == 0xC0 && p[1]) { cp = ((p[0] & 0x1Fu) << 6) | (p[1] & 0x3Fu); len = 2; }
        else if ((*p & 0xF0) == 0xE0 && p[1] && p[2]) { cp = ((p[0] & 0x0Fu) << 12) | ((p[1] & 0x3Fu) << 6) | (p[2] & 0x3Fu); len = 3; }
        else if ((*p & 0xF8) == 0xF0 && p[1] && p[2] && p[3]) { cp = ((p[0] & 0x07u) << 18) | ((p[1] & 0x3Fu) << 12) | ((p[2] & 0x3Fu) << 6) | (p[3] & 0x3Fu); len = 4; }
        else { p++; continue; }
        p += len;
        int id = vocab_lookup(cp);
        if (id > 0) ids[n++] = id;
    }
    return n;
}

int jbv_kokoro_synth(const char *voice, const char *ipa, float speed, jbv_audio *out)
{
    if (!out) return -1;
    out->samples = NULL; out->count = 0; out->sample_rate = 24000;
    if (!voice || !ipa) return -1;
    for (const char *c = voice; *c; c++) if (!((*c >= 'a' && *c <= 'z') || *c == '_')) return -1; /* no path tricks */

    int64_t ids[KOKORO_MAX_TOKENS + 2];
    int n = tokenize(ipa, ids + 1, KOKORO_MAX_TOKENS);
    if (n <= 0) return 0;
    ids[0] = 0; ids[n + 1] = 0;

    char path[1200];
    snprintf(path, sizeof path, "%s/%s.bin", g_voices, voice);
    FILE *f = fopen(path, "rb");
    if (!f) return -2;
    float *style = (float *)malloc(KOKORO_STYLE_DIM * sizeof(float));
    int row = n < 509 ? n : 509;
    int ok = style && fseek(f, (long)row * KOKORO_STYLE_DIM * (long)sizeof(float), SEEK_SET) == 0 &&
             fread(style, sizeof(float), KOKORO_STYLE_DIM, f) == KOKORO_STYLE_DIM;
    fclose(f);
    if (!ok) { free(style); return -3; }

    if (speed < 0.5f) speed = 0.5f;
    if (speed > 2.0f) speed = 2.0f;

    int status = 0;
    pthread_mutex_lock(&g_lock);
    OrtValue *in[3] = {0}, *outv = NULL;
    int64_t ishape[2] = {1, n + 2}, sshape[2] = {1, KOKORO_STYLE_DIM}, spshape[1] = {1};
    if ((status = ensure_session()) != 0) goto done;
    if (check(g_api->CreateTensorWithDataAsOrtValue(g_mem, ids, (size_t)(n + 2) * sizeof(int64_t), ishape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &in[0]))
     || check(g_api->CreateTensorWithDataAsOrtValue(g_mem, style, KOKORO_STYLE_DIM * sizeof(float), sshape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in[1]))
     || check(g_api->CreateTensorWithDataAsOrtValue(g_mem, &speed, sizeof(float), spshape, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in[2]))) {
        status = -7; goto done;
    }
    {
        const char *names[3] = {"input_ids", "style", "speed"};
        const char *onames[1] = {"waveform"};
        if (check(g_api->Run(g_sess, NULL, names, (const OrtValue *const *)in, 3, onames, 1, &outv))) { status = -8; goto done; }
        float *data = NULL;
        OrtTensorTypeAndShapeInfo *info = NULL;
        size_t count = 0;
        if (check(g_api->GetTensorMutableData(outv, (void **)&data)) ||
            check(g_api->GetTensorTypeAndShape(outv, &info))) { status = -9; goto done; }
        g_api->GetTensorShapeElementCount(info, &count);
        g_api->ReleaseTensorTypeAndShapeInfo(info);
        if (count > 0 && data) {
            short *pcm = (short *)malloc(count * sizeof(short));
            if (!pcm) { status = -10; goto done; }
            for (size_t i = 0; i < count; i++) {
                float v = data[i] * 32767.0f;
                pcm[i] = (short)(v > 32767.0f ? 32767 : (v < -32768.0f ? -32768 : v));
            }
            out->samples = pcm;
            out->count = (int)count;
        }
    }
done:
    for (int i = 0; i < 3; i++) if (in[i]) g_api->ReleaseValue(in[i]);
    if (outv) g_api->ReleaseValue(outv);
    pthread_mutex_unlock(&g_lock);
    free(style);
    return status;
}

#endif
