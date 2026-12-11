/* Local, opt-in OpenVoice Q8 model audit runner. No VoiceOver or network use. */
#include "jbv_engine.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>

#ifndef JBV_HAVE_ORT
int jbv_openvoice_audit_run(const char *encoder_path, const char *converter_path,
                            int frames, int prefer_coreml, jbv_openvoice_audit_result *out)
{
    (void)encoder_path; (void)converter_path; (void)frames; (void)prefer_coreml;
    if (out) memset(out, 0, sizeof(*out));
    return -1;
}
#else
#include "onnxruntime_c_api.h"

static const OrtApi *oa_api;
static OrtEnv *oa_env;

static double oa_now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1000000.0;
}

static int oa_check(OrtStatus *status)
{
    if (!status) return 0;
    if (oa_api) {
        fprintf(stderr, "openvoice audit: %s\n", oa_api->GetErrorMessage(status));
        oa_api->ReleaseStatus(status);
    }
    return -1;
}

static int oa_env_ready(void)
{
    if (oa_env) return 0;
    oa_api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!oa_api) return -1;
    return oa_check(oa_api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "jbv-openvoice-audit", &oa_env));
}

static void oa_mkdirs(const char *path)
{
    char buf[512];
    size_t n;
    if (!path) return;
    n = strlen(path);
    if (n == 0 || n >= sizeof(buf)) return;
    memcpy(buf, path, n + 1);
    for (char *p = buf + 1; *p; p++) {
        if (*p == '/') { *p = 0; mkdir(buf, 0700); *p = '/'; }
    }
    mkdir(buf, 0700);
}

static void oa_cache_path(char *out, size_t out_size, const char *model_kind)
{
    const char *home = getenv("HOME");
    if (!home || !*home) home = "/tmp";
    snprintf(out, out_size, "%s/Library/Caches/JoyBringer/OpenVoice/9383bf8b636a05319f94a4bb181777f32f6f8dfd/%s",
             home, model_kind);
    oa_mkdirs(out);
}

/* Present in ONNX Runtime builds that include the Core ML execution provider.
 * Weak import keeps older/non-CoreML frameworks safely on CPU. */
extern OrtStatus *OrtSessionOptionsAppendExecutionProvider_CoreML(
    OrtSessionOptions *options, uint32_t coreml_flags) __attribute__((weak_import));

static int oa_append_coreml(OrtSessionOptions *options, const char *cache_dir,
                            jbv_openvoice_audit_result *out)
{
    if (!options || !out) return 0;
    out->coreml_requested = 1;
    out->profile_requested = 1;
    out->cache_requested = 1;
    if (oa_api->SessionOptionsAppendExecutionProvider) {
        const char *keys[] = {"MLComputeUnits", "ModelFormat", "ProfileComputePlan", "ModelCacheDirectory"};
        const char *vals[] = {"CPUAndNeuralEngine", "MLProgram", "1", cache_dir};
        OrtStatus *s = oa_api->SessionOptionsAppendExecutionProvider(
            options, "CoreML", keys, vals, 4);
        if (!s) {
            out->coreml_registered = 1;
            out->profile_configured = 1;
            out->cache_configured = 1;
            snprintf(out->cache_directory, sizeof(out->cache_directory), "%s", cache_dir);
            snprintf(out->diagnostic, sizeof(out->diagnostic),
                     "Core ML compute-plan profiling and the pinned compiled-model cache were accepted.");
            return 1;
        }
        oa_check(s);
    }
    if (oa_api->GetEpDevices && oa_api->EpDevice_EpName &&
        oa_api->SessionOptionsAppendExecutionProvider_V2) {
        const OrtEpDevice *const *devices = NULL;
        size_t count = 0;
        if (!oa_check(oa_api->GetEpDevices(oa_env, &devices, &count)) && devices) {
            for (size_t i = 0; i < count; i++) {
                const char *name = oa_api->EpDevice_EpName(devices[i]);
                if (!name || (strcmp(name, "CoreML") != 0 &&
                              strcmp(name, "CoreMLExecutionProvider") != 0)) continue;
                const char *keys[] = {"ProfileComputePlan", "ModelCacheDirectory"};
                const char *vals[] = {"1", cache_dir};
                OrtStatus *s = oa_api->SessionOptionsAppendExecutionProvider_V2(
                    options, oa_env, &devices[i], 1, keys, vals, 2);
                if (!s) {
                    out->coreml_registered = 1;
                    out->profile_configured = 1;
                    out->cache_configured = 1;
                    snprintf(out->cache_directory, sizeof(out->cache_directory), "%s", cache_dir);
                    snprintf(out->diagnostic, sizeof(out->diagnostic),
                             "Compute-plan profiling requested; inspect the Core ML diagnostic log for per-node hardware dispatch.");
                    return 1;
                }
                oa_check(s);
            }
        }
    }
    if (OrtSessionOptionsAppendExecutionProvider_CoreML) {
        const uint32_t flags = 0x004u | 0x010u;
        OrtStatus *s = OrtSessionOptionsAppendExecutionProvider_CoreML(options, flags);
        if (!s) {
            out->coreml_registered = 1;
            snprintf(out->diagnostic, sizeof(out->diagnostic),
                     "Core ML provider registered through the legacy API; compute-plan and cache options were unavailable.");
            return 1;
        }
        oa_check(s);
    }
    return 0;
}

int jbv_openvoice_audit_run(const char *encoder_path, const char *converter_path,
                            int frames, int prefer_coreml, jbv_openvoice_audit_result *out)
{
    if (!out || !encoder_path || !converter_path || frames < 8 || frames > 256) return -1;
    memset(out, 0, sizeof(*out));
    out->frames = frames;
    if (oa_env_ready() != 0) return -2;

    OrtSessionOptions *encoder_opts = NULL, *converter_opts = NULL;
    OrtSession *encoder = NULL, *converter = NULL;
    OrtMemoryInfo *memory = NULL;
    OrtValue *enc_in = NULL, *enc_out = NULL;
    OrtValue *conv_in[4] = {0}, *conv_out = NULL;
    int status = -1;

    char encoder_cache[512], converter_cache[512];
    oa_cache_path(encoder_cache, sizeof(encoder_cache), "encoder");
    oa_cache_path(converter_cache, sizeof(converter_cache), "converter");
    if (oa_check(oa_api->CreateSessionOptions(&encoder_opts))) goto done;
    if (oa_check(oa_api->CreateSessionOptions(&converter_opts))) goto done;
    oa_api->SetIntraOpNumThreads(encoder_opts, 2);
    oa_api->SetInterOpNumThreads(encoder_opts, 1);
    oa_api->SetSessionGraphOptimizationLevel(encoder_opts, ORT_ENABLE_BASIC);
    oa_api->DisableCpuMemArena(encoder_opts);
    oa_api->DisableMemPattern(encoder_opts);
    oa_api->SetIntraOpNumThreads(converter_opts, 2);
    oa_api->SetInterOpNumThreads(converter_opts, 1);
    oa_api->SetSessionGraphOptimizationLevel(converter_opts, ORT_ENABLE_BASIC);
    oa_api->DisableCpuMemArena(converter_opts);
    oa_api->DisableMemPattern(converter_opts);
    if (prefer_coreml) {
        oa_append_coreml(encoder_opts, encoder_cache, out);
        oa_append_coreml(converter_opts, converter_cache, out);
    }
    if (oa_check(oa_api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memory))) goto done;

    double t = oa_now_ms();
    if (oa_check(oa_api->CreateSession(oa_env, encoder_path, encoder_opts, &encoder))) goto done;
    out->encoder_load_ms = oa_now_ms() - t;
    t = oa_now_ms();
    if (oa_check(oa_api->CreateSession(oa_env, converter_path, converter_opts, &converter))) goto done;
    out->converter_load_ms = oa_now_ms() - t;

    size_t spec_count = (size_t)frames * 513;
    float *spec = (float *)calloc(spec_count, sizeof(float));
    float *spec_t = (float *)calloc(spec_count, sizeof(float));
    float *embedding = (float *)calloc(256, sizeof(float));
    if (!spec || !spec_t || !embedding) { free(spec); free(spec_t); free(embedding); goto done; }
    for (size_t i = 0; i < spec_count; i++) {
        /* Deterministic, low-energy synthetic magnitude spectrum. */
        spec[i] = 0.001f + (float)((i % 97) + 1) * 0.00001f;
        int frame = (int)(i / 513), bin = (int)(i % 513);
        spec_t[(size_t)bin * frames + frame] = spec[i];
    }
    int64_t enc_shape[3] = {1, frames, 513};
    if (oa_check(oa_api->CreateTensorWithDataAsOrtValue(memory, spec, spec_count * sizeof(float),
            enc_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &enc_in))) goto free_arrays;
    t = oa_now_ms();
    {
        const char *names[1] = {"spec"};
        const char *outputs[1] = {"tone_embedding"};
        if (oa_check(oa_api->Run(encoder, NULL, names, (const OrtValue *const *)&enc_in, 1,
                                 outputs, 1, &enc_out))) goto free_arrays;
    }
    out->encoder_run_ms = oa_now_ms() - t;
    {
        float *data = NULL;
        if (oa_check(oa_api->GetTensorMutableData(enc_out, (void **)&data)) || !data) goto free_arrays;
        memcpy(embedding, data, 256 * sizeof(float));
    }

    int64_t conv_spec_shape[3] = {1, 513, frames};
    int64_t length = frames;
    int64_t length_shape[1] = {1};
    int64_t emb_shape[3] = {1, 256, 1};
    if (oa_check(oa_api->CreateTensorWithDataAsOrtValue(memory, spec_t, spec_count * sizeof(float),
            conv_spec_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &conv_in[0])) ||
        oa_check(oa_api->CreateTensorWithDataAsOrtValue(memory, &length, sizeof(length),
            length_shape, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &conv_in[1])) ||
        oa_check(oa_api->CreateTensorWithDataAsOrtValue(memory, embedding, 256 * sizeof(float),
            emb_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &conv_in[2])) ||
        oa_check(oa_api->CreateTensorWithDataAsOrtValue(memory, embedding, 256 * sizeof(float),
            emb_shape, 3, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &conv_in[3]))) goto free_arrays;
    t = oa_now_ms();
    {
        const char *names[4] = {"spec", "spec_lengths", "src_g", "tgt_g"};
        const char *outputs[1] = {"audio"};
        if (oa_check(oa_api->Run(converter, NULL, names, (const OrtValue *const *)conv_in, 4,
                                 outputs, 1, &conv_out))) goto free_arrays;
    }
    out->converter_run_ms = oa_now_ms() - t;
    {
        OrtTensorTypeAndShapeInfo *shape = NULL;
        size_t count = 0;
        if (oa_check(oa_api->GetTensorTypeAndShape(conv_out, &shape)) == 0) {
            oa_api->GetTensorShapeElementCount(shape, &count);
            oa_api->ReleaseTensorTypeAndShapeInfo(shape);
        }
        out->output_samples = (int)(count > 2147483647 ? 2147483647 : count);
    }
    if (conv_out) { oa_api->ReleaseValue(conv_out); conv_out = NULL; }
    {
        const char *names[4] = {"spec", "spec_lengths", "src_g", "tgt_g"};
        const char *outputs[1] = {"audio"};
        double sum = 0.0, minimum = 1.0e30, maximum = 0.0;
        const int warm_count = 4;
        for (int i = 0; i < warm_count; i++) {
            t = oa_now_ms();
            if (oa_check(oa_api->Run(converter, NULL, names, (const OrtValue *const *)conv_in, 4,
                                     outputs, 1, &conv_out))) goto free_arrays;
            double elapsed = oa_now_ms() - t;
            sum += elapsed;
            if (elapsed < minimum) minimum = elapsed;
            if (elapsed > maximum) maximum = elapsed;
            oa_api->ReleaseValue(conv_out);
            conv_out = NULL;
        }
        out->warm_count = warm_count;
        out->converter_warm_avg_ms = sum / (double)warm_count;
        out->converter_warm_min_ms = minimum;
        out->converter_warm_max_ms = maximum;
    }
    out->success = 1;
    status = 0;

free_arrays:
    free(spec); free(spec_t); free(embedding);
done:
    for (int i = 0; i < 4; i++) if (conv_in[i]) oa_api->ReleaseValue(conv_in[i]);
    if (conv_out) oa_api->ReleaseValue(conv_out);
    if (enc_in) oa_api->ReleaseValue(enc_in);
    if (enc_out) oa_api->ReleaseValue(enc_out);
    if (converter) oa_api->ReleaseSession(converter);
    if (encoder) oa_api->ReleaseSession(encoder);
    if (memory) oa_api->ReleaseMemoryInfo(memory);
    if (converter_opts) oa_api->ReleaseSessionOptions(converter_opts);
    if (encoder_opts) oa_api->ReleaseSessionOptions(encoder_opts);
    return status;
}
#endif
