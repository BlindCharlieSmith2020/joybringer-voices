/* Voice Studio DSP tests: parameter mapping, pitch/size shifting, effects sanity, analysis.
 * Build: cc -O2 -IEngine/include tests/jbv_fx_test.c Engine/jbv_fx.c -lm -o jbv_fx_test
 * SPDX-License-Identifier: GPL-2.0-or-later */
#include "jbv_fx.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int failures = 0;
static void near(const char *what, double got, double want, double tol)
{
    int ok = fabs(got - want) <= tol;
    printf("%s %s: %.4f (want %.4f +/- %.4f)\n", ok ? "ok  " : "FAIL", what, got, want, tol);
    if (!ok) failures++;
}
static void truth(const char *what, int cond)
{
    printf("%s %s\n", cond ? "ok  " : "FAIL", what);
    if (!cond) failures++;
}

#define SR 22050

/* A buzzy voiced test tone with a vowel-like spectral tilt. */
static float *voiced(int n, double f0)
{
    float *x = calloc((size_t)n, sizeof(float));
    for (int i = 0; i < n; i++) {
        double t = (double)i / SR, v = 0;
        for (int h = 1; h * f0 < 5000; h++) {
            double formant = exp(-pow((h * f0 - 700) / 400, 2)) + 0.5 * exp(-pow((h * f0 - 1800) / 500, 2)) + 0.05;
            v += formant * sin(2 * M_PI * h * f0 * t) / h;
        }
        x[i] = (float)(0.3 * v);
    }
    return x;
}

static int bounded(const float *x, int n)
{
    for (int i = 0; i < n; i++) if (x[i] != x[i] || fabsf(x[i]) > 1.0001f) return 0;
    return 1;
}

int main(void)
{
    /* --- mapping */
    near("semitones +12 -> ratio", jbv_fx_ratio_from_semitones(12), 2.0, 1e-4);
    near("semitones -12 -> ratio", jbv_fx_ratio_from_semitones(-12), 0.5, 1e-4);
    near("semitones +7 -> ratio", jbv_fx_ratio_from_semitones(7), 1.4983, 1e-3);
    near("size +100 (bigger) -> formant ratio", jbv_fx_formant_ratio(100), 0.70711, 1e-4);
    near("size -100 (smaller) -> formant ratio", jbv_fx_formant_ratio(-100), 1.41421, 1e-4);
    near("size clamps at 100", jbv_fx_formant_ratio(400), 0.70711, 1e-4);
    near("+6 dB -> gain", jbv_fx_db_to_gain(6), 1.9953, 1e-3);
    near("-12 dB -> gain", jbv_fx_db_to_gain(-12), 0.2512, 1e-3);
    near("EQ bass band Hz", jbv_fx_eq_band_hz(0), 150, 0);
    near("EQ treble band Hz", jbv_fx_eq_band_hz(4), 6500, 0);
    truth("room names", strcmp(jbv_fx_room_name(JBV_ROOM_CAVE), "Cave") == 0 && strcmp(jbv_fx_room_name(JBV_ROOM_STADIUM), "Stadium") == 0);
    truth("filter names", strcmp(jbv_fx_filter_name(JBV_FILTER_OLD_RADIO), "Old radio") == 0);
    float rt = 0, sz = 0, dp = 0, pd = 0;
    truth("cave room info", jbv_fx_room_info(JBV_ROOM_CAVE, &rt, &sz, &dp, &pd) == 0 && rt > 2 && pd > 20);
    truth("room off has no info", jbv_fx_room_info(JBV_ROOM_OFF, &rt, &sz, &dp, &pd) != 0);

    jbv_fx_params p;
    jbv_fx_defaults(&p);
    truth("defaults are neutral", jbv_fx_is_neutral(&p));
    near("defaults cost nothing", jbv_fx_cost(&p), 0, 0);
    p.pitch_semitones = 40; p.echo_feedback = 200; p.crush_bits = 1; p.crush_hz = 50; p.reverb_room = 99; p.eq_db[2] = -30;
    jbv_fx_clamp(&p);
    near("clamp pitch", p.pitch_semitones, 12, 0);
    near("clamp echo feedback", p.echo_feedback, 90, 0);
    near("clamp bits", p.crush_bits, 2, 0);
    near("clamp crush rate", p.crush_hz, 1000, 0);
    near("clamp room", p.reverb_room, JBV_ROOM_COUNT - 1, 0);
    near("clamp eq", p.eq_db[2], -12, 0);
    truth("clamped settings are not neutral", !jbv_fx_is_neutral(&p));

    /* --- pitch shift keeps length and moves f0 */
    int n = SR * 2;
    float *x = voiced(n, 150);
    jbv_fx_analysis a0, a1;
    jbv_fx_analyze(x, n, SR, &a0);
    near("analysis finds 150 Hz", a0.f0_hz, 150, 4);
    truth("analysis finds voiced audio", a0.voiced_seconds > 1.5f);

    float *y = NULL; int yn = 0;
    jbv_fx_defaults(&p); p.pitch_semitones = 12;
    truth("shift +12 ok", jbv_fx_shift(&p, x, n, SR, &y, &yn) == 0);
    near("shift keeps length", yn, n, 0);
    jbv_fx_analyze(y, yn, SR, &a1);
    near("shift +12 -> 300 Hz", a1.f0_hz, 300, 12);
    truth("shift output bounded", bounded(y, yn));
    jbv_fx_free_buffer(y);

    jbv_fx_defaults(&p); p.pitch_semitones = -5;
    jbv_fx_shift(&p, x, n, SR, &y, &yn);
    jbv_fx_analyze(y, yn, SR, &a1);
    near("shift -5 -> 112.4 Hz", a1.f0_hz, 150 * pow(2, -5 / 12.0), 5);
    jbv_fx_free_buffer(y);

    jbv_fx_defaults(&p); p.size_percent = -80;   /* smaller: brighter, same pitch */
    jbv_fx_shift(&p, x, n, SR, &y, &yn);
    jbv_fx_analyze(y, yn, SR, &a1);
    near("size keeps pitch", a1.f0_hz, 150, 6);
    truth("smaller size is brighter", a1.centroid_hz > a0.centroid_hz * 1.1f);
    near("size keeps length", yn, n, 0);
    jbv_fx_free_buffer(y);

    /* --- echo: an impulse comes back after the delay */
    jbv_fx_defaults(&p); p.echo_mix = 100; p.echo_delay_ms = 100; p.echo_feedback = 0;
    jbv_fx *fx = jbv_fx_new(&p, SR);
    float *imp = calloc(SR, sizeof(float)); imp[0] = 0.5f;
    jbv_fx_process(fx, imp, SR);
    near("echo returns at 100 ms", imp[SR / 10], 0.4, 0.02);
    near("echo is silent before", imp[SR / 20], 0, 1e-6);
    truth("echo tail reported", jbv_fx_tail_samples(fx) >= SR / 10);
    jbv_fx_free(fx); free(imp);

    /* --- every room rings out, stays bounded */
    for (int room = 1; room < JBV_ROOM_COUNT; room++) {
        jbv_fx_defaults(&p); p.reverb_room = room; p.reverb_mix = 60;
        fx = jbv_fx_new(&p, SR);
        int tail = jbv_fx_tail_samples(fx);
        float *buf = calloc((size_t)(n + tail), sizeof(float));
        memcpy(buf, x, (size_t)n * sizeof(float));
        jbv_fx_process(fx, buf, n + tail);
        double late = 0; for (int i = n + tail / 10; i < n + tail / 5; i++) late += fabs(buf[i]);
        char what[80]; snprintf(what, sizeof what, "reverb %s rings and stays bounded", jbv_fx_room_name(room));
        truth(what, late > 0 && bounded(buf, n + tail) && tail <= SR * 6 / 5);
        free(buf); jbv_fx_free(fx);
    }

    /* --- everything at once: bounded, no NaN, and how fast */
    jbv_fx_defaults(&p);
    p.pitch_semitones = 3; p.size_percent = 20; p.echo_mix = 40; p.reverb_room = JBV_ROOM_HALL; p.reverb_mix = 40;
    p.chorus = 60; p.flanger = 40; p.phaser = 50; p.distortion = 50; p.ring_hz = 60; p.ring_mix = 50;
    p.crush_bits = 8; p.crush_hz = 8000; p.filter = JBV_FILTER_OLD_RADIO; p.tremolo_hz = 5; p.tremolo_depth = 40;
    for (int b = 0; b < JBV_FX_EQ_BANDS; b++) p.eq_db[b] = (float)(b * 3 - 6);
    p.volume_db = 12;
    clock_t t0 = clock();
    int reps = 5;
    for (int r = 0; r < reps; r++) {
        jbv_fx_shift(&p, x, n, SR, &y, &yn);
        fx = jbv_fx_new(&p, SR);
        jbv_fx_process(fx, y, yn);
        if (r == 0) truth("all effects bounded", bounded(y, yn));
        jbv_fx_free(fx); jbv_fx_free_buffer(y);
    }
    double secs = (double)(clock() - t0) / CLOCKS_PER_SEC;
    printf("info all effects: %.1f ms per second of speech on this machine (%.2f%% of real time), cost estimate %.1f\n",
           secs * 1000 / (reps * 2.0), secs / (reps * 2.0) * 100, jbv_fx_cost(&p));
    truth("all effects faster than 10x real time", secs / (reps * 2.0) < 0.1);

    /* streaming state across chunks matches one long call */
    jbv_fx_defaults(&p); p.chorus = 50; p.echo_mix = 30; p.reverb_room = JBV_ROOM_SMALL; p.reverb_mix = 30;
    jbv_fx *f1 = jbv_fx_new(&p, SR), *f2 = jbv_fx_new(&p, SR);
    float *A = malloc((size_t)n * sizeof(float)), *B = malloc((size_t)n * sizeof(float));
    memcpy(A, x, (size_t)n * sizeof(float)); memcpy(B, x, (size_t)n * sizeof(float));
    jbv_fx_process(f1, A, n);
    jbv_fx_process(f2, B, 1000); jbv_fx_process(f2, B + 1000, n - 1000);
    double diff = 0; for (int i = 0; i < n; i++) diff = fmax(diff, fabs(A[i] - B[i]));
    near("chunked processing matches", diff, 0, 1e-6);
    jbv_fx_reset(f2);
    memcpy(B, x, (size_t)n * sizeof(float));
    jbv_fx_process(f2, B, n);
    diff = 0; for (int i = 0; i < n; i++) diff = fmax(diff, fabs(A[i] - B[i]));
    near("reset starts clean", diff, 0, 1e-6);
    jbv_fx_free(f1); jbv_fx_free(f2); free(A); free(B);

    /* --- matching a recording */
    float *z = voiced(n, 210);
    jbv_fx_analysis tgt;
    jbv_fx_analyze(z, n, SR, &tgt);
    jbv_fx_defaults(&p);
    jbv_fx_match(&tgt, &a0, &p);
    near("match pitch 150 -> 210 Hz", p.pitch_semitones, 12 * log2(210 / 150.0), 0.5);
    truth("match keeps EQ within limits", fabsf(p.eq_db[0]) <= 8 && p.eq_db[4] <= 4);
    jbv_fx_analysis silent; float zeros[4000] = {0};
    truth("silence has no voice", jbv_fx_analyze(zeros, 4000, SR, &silent) != 0 && silent.f0_hz == 0);
    free(z); free(x);

    printf(failures ? "\n%d FAILED\n" : "\nall Voice Studio DSP tests passed\n", failures);
    return failures ? 1 : 0;
}
