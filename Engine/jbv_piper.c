/*
 * Piper-format VITS voice (en_GB-vctk-medium, CC BY 4.0) run with ONNX Runtime's
 * C API. Our own runner, written for this app; it does not use the GPL-3 Piper
 * engine. Phonemes come from eSpeak NG (with Māori words in mi rules).
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#include "jbv_engine.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "jbv_piper_vocab.h"

#define PIPER_MAX_PHONEMES 1200

static int single_id(unsigned cp)
{
    int lo = 0, hi = (int)(sizeof jbv_piper_vocab / sizeof jbv_piper_vocab[0]) - 1;
    while (lo <= hi) {
        int mid = (lo + hi) / 2;
        if (jbv_piper_vocab[mid].cp == cp) return jbv_piper_vocab[mid].id;
        if (jbv_piper_vocab[mid].cp < cp) lo = mid + 1; else hi = mid - 1;
    }
    return -1;
}

static int pair_id(unsigned a, unsigned b)
{
    for (unsigned i = 0; i < sizeof jbv_piper_pairs / sizeof jbv_piper_pairs[0]; i++)
        if (jbv_piper_pairs[i].a == a && jbv_piper_pairs[i].b == b) return jbv_piper_pairs[i].id;
    return -1;
}

static int decode(const unsigned char **pp, unsigned *cp)
{
    const unsigned char *p = *pp;
    if (!*p) return 0;
    if (*p < 0x80) { *cp = *p; *pp = p + 1; return 1; }
    if ((*p & 0xE0) == 0xC0 && p[1]) { *cp = ((p[0] & 0x1Fu) << 6) | (p[1] & 0x3Fu); *pp = p + 2; return 1; }
    if ((*p & 0xF0) == 0xE0 && p[1] && p[2]) { *cp = ((p[0] & 0x0Fu) << 12) | ((p[1] & 0x3Fu) << 6) | (p[2] & 0x3Fu); *pp = p + 3; return 1; }
    if ((*p & 0xF8) == 0xF0 && p[1] && p[2] && p[3]) { *cp = ((p[0] & 0x07u) << 18) | ((p[1] & 0x3Fu) << 12) | ((p[2] & 0x3Fu) << 6) | (p[3] & 0x3Fu); *pp = p + 4; return 1; }
    *cp = 0xFFFD; *pp = p + 1; return 1;
}

/* Piper ids: ^ _ (id _)* $ , vowel clusters merged. Exposed for tests. */
int jbv_piper_ids(const char *ipa, long long *ids, int max)
{
    unsigned cps[PIPER_MAX_PHONEMES];
    int n = 0, k = 0;
    const unsigned char *p = (const unsigned char *)ipa;
    unsigned cp;
    while (n < PIPER_MAX_PHONEMES && decode(&p, &cp)) {
        if (cp == '\n' || cp == '\t') cp = ' ';
        cps[n++] = cp;
    }
    if (max < 3) return 0;
    ids[k++] = 1; ids[k++] = 0;
    for (int i = 0; i < n && k + 3 < max; i++) {
        int id = -1;
        if (i + 1 < n && (id = pair_id(cps[i], cps[i + 1])) >= 0) i++;
        else id = single_id(cps[i]);
        if (id < 0) continue;
        ids[k++] = id; ids[k++] = 0;
    }
    ids[k++] = 2;
    return k;
}

#ifndef JBV_HAVE_ORT
int jbv_piper_init(const char *model_path) { (void)model_path; return -1; }
int jbv_piper_synth(const char *ipa, int speaker, float length_scale, float noise_scale,
                    float noise_w, jbv_audio *out)
{
    (void)ipa; (void)speaker; (void)length_scale; (void)noise_scale; (void)noise_w;
    if (out) { out->samples = NULL; out->count = 0; out->sample_rate = 22050; }
    return -1;
}
#else

#include <pthread.h>
#include "onnxruntime_c_api.h"
static const OrtApi *p_api;
static OrtEnv *p_env;
static OrtSession *p_sess;
static OrtMemoryInfo *p_mem;
static char p_model[1024];
static pthread_mutex_t p_lock = PTHREAD_MUTEX_INITIALIZER;

static int pcheck(OrtStatus *st)
{
    if (!st) return 0;
    fprintf(stderr, "piper: %s\n", p_api->GetErrorMessage(st));
    p_api->ReleaseStatus(st);
    return -1;
}

int jbv_piper_init(const char *model_path)
{
    if (!model_path) return -1;
    pthread_mutex_lock(&p_lock);
    snprintf(p_model, sizeof p_model, "%s", model_path);
    pthread_mutex_unlock(&p_lock);
    return 0;
}

static int p_ensure(void)
{
    if (p_sess) return 0;
    if (!p_model[0]) return -1;
    p_api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!p_api) return -2;
    if (!p_env && pcheck(p_api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "jbv-piper", &p_env))) return -3;
    OrtSessionOptions *o = NULL;
    if (pcheck(p_api->CreateSessionOptions(&o))) return -4;
    p_api->SetIntraOpNumThreads(o, 2);
    p_api->SetInterOpNumThreads(o, 1);
    p_api->SetSessionGraphOptimizationLevel(o, ORT_ENABLE_BASIC);
    p_api->DisableCpuMemArena(o);
    p_api->DisableMemPattern(o);
    int r = pcheck(p_api->CreateSession(p_env, p_model, o, &p_sess));
    p_api->ReleaseSessionOptions(o);
    if (r) { p_sess = NULL; return -5; }
    if (!p_mem && pcheck(p_api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &p_mem))) return -6;
    return 0;
}

int jbv_piper_synth(const char *ipa, int speaker, float length_scale, float noise_scale,
                    float noise_w, jbv_audio *out)
{
    if (!out) return -1;
    out->samples = NULL; out->count = 0; out->sample_rate = 22050;
    if (!ipa) return -1;
    long long *ids = (long long *)malloc(sizeof(long long) * (PIPER_MAX_PHONEMES * 2 + 8));
    if (!ids) return -1;
    int n = jbv_piper_ids(ipa, ids, PIPER_MAX_PHONEMES * 2 + 8);
    if (n <= 3) { free(ids); return 0; }
    if (length_scale < 0.3f) length_scale = 0.3f;
    if (length_scale > 3.0f) length_scale = 3.0f;
    int64_t len = n, sid = speaker;
    float scales[3] = {noise_scale, length_scale, noise_w};
    int status = 0;
    pthread_mutex_lock(&p_lock);
    OrtValue *in[4] = {0}, *outv = NULL;
    int64_t ishape[2] = {1, n}, one[1] = {1}, three[1] = {3};
    if ((status = p_ensure()) != 0) goto done;
    if (pcheck(p_api->CreateTensorWithDataAsOrtValue(p_mem, ids, (size_t)n * sizeof(int64_t), ishape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &in[0]))
     || pcheck(p_api->CreateTensorWithDataAsOrtValue(p_mem, &len, sizeof len, one, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &in[1]))
     || pcheck(p_api->CreateTensorWithDataAsOrtValue(p_mem, scales, sizeof scales, three, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in[2]))
     || pcheck(p_api->CreateTensorWithDataAsOrtValue(p_mem, &sid, sizeof sid, one, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &in[3]))) {
        status = -7; goto done;
    }
    {
        const char *names[4] = {"input", "input_lengths", "scales", "sid"};
        const char *onames[1] = {"output"};
        if (pcheck(p_api->Run(p_sess, NULL, names, (const OrtValue *const *)in, 4, onames, 1, &outv))) { status = -8; goto done; }
        float *data = NULL;
        OrtTensorTypeAndShapeInfo *info = NULL;
        size_t count = 0;
        if (pcheck(p_api->GetTensorMutableData(outv, (void **)&data)) ||
            pcheck(p_api->GetTensorTypeAndShape(outv, &info))) { status = -9; goto done; }
        p_api->GetTensorShapeElementCount(info, &count);
        p_api->ReleaseTensorTypeAndShapeInfo(info);
        if (count && data) {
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
    for (int i = 0; i < 4; i++) if (in[i]) p_api->ReleaseValue(in[i]);
    if (outv) p_api->ReleaseValue(outv);
    pthread_mutex_unlock(&p_lock);
    free(ids);
    return status;
}
#endif
