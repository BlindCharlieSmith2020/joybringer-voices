/* Host-side tests for the JoyBringer Voices engine.
 * SPDX-License-Identifier: GPL-2.0-or-later */
#include "jbv_engine.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures = 0;
static void expect(const char *what, const char *got, const char *want)
{
    if (strcmp(got, want) != 0) {
        printf("FAIL %s: got \"%s\" want \"%s\"\n", what, got, want);
        failures++;
    } else {
        printf("ok   %s: \"%s\"\n", what, got);
    }
}

static void write_wav(const char *path, const jbv_audio *a)
{
    FILE *f = fopen(path, "wb");
    if (!f) return;
    int data = a->count * 2, rate = a->sample_rate, br = rate * 2;
    int riff = 36 + data, fmt = 16; short pcm = 1, ch = 1, align = 2, bits = 16;
    fwrite("RIFF", 1, 4, f); fwrite(&riff, 4, 1, f); fwrite("WAVEfmt ", 1, 8, f);
    fwrite(&fmt, 4, 1, f); fwrite(&pcm, 2, 1, f); fwrite(&ch, 2, 1, f); fwrite(&rate, 4, 1, f);
    fwrite(&br, 4, 1, f); fwrite(&align, 2, 1, f); fwrite(&bits, 2, 1, f);
    fwrite("data", 1, 4, f); fwrite(&data, 4, 1, f); fwrite(a->samples, 2, (size_t)a->count, f);
    fclose(f);
}

int main(int argc, char **argv)
{
    const char *data = argc > 1 ? argv[1] : "Resources";
    const char *outdir = argc > 2 ? argv[2] : NULL;
    char *s;
    s = jbv_spoonerise("Settings heading"); expect("spoon", s, "Hettings seading"); free(s);
    s = jbv_spoonerise("Charlie loves Stella, the rottweiler."); expect("spoon2", s, "Larlie choves Stella, re thottweiler."); free(s);
    s = jbv_spoonerise("Back button"); expect("spoon3", s, "Back button"); free(s);
    s = jbv_spoonerise("Play music now please"); expect("spoon4", s, "May plusic plow nease"); free(s);
    s = jbv_spoonerise("OK Google"); expect("spoon5", s, "GOK Oogle"); free(s);
    s = jbv_reverse_words("Charlie"); expect("rev", s, "eilrahc"); free(s);
    s = jbv_reverse_words("Kia ora, Whang\xc4\x81rei!"); expect("rev2", s, "aik aro, ier\xc4\x81gnahw!"); free(s);

    if (jbv_espeak_init(data) != 0) { printf("FAIL espeak init\n"); return 1; }
    const char *voices[] = {"en-NZ", "en-NZ+jbv-nvsp-nz", "en-NZ+klatt6", "piqd+jbv-klingon",
                            "en-NZ+jbv-captain", "en-NZ+jbv-spoonerbot", "en-NZ+Mr serious", "en-NZ+m3",
                            "en-NZ+betty3", "en-NZ+Denis4", "en-NZ+doctor_dennis", "en-NZ+marcelo_2",
                            "en-NZ+Jason2"};
    for (unsigned i = 0; i < sizeof voices / sizeof *voices; i++) {
        jbv_audio a;
        int r = jbv_espeak_synth(voices[i], "Kia ora Charlie, fish and chips in Whang\xc4\x81rei.", 175, 50, 50, 0, &a);
        printf("%s espeak %-22s r=%d samples=%d rate=%d\n", (r == 0 && a.count > 8000) ? "ok  " : "FAIL",
               voices[i], r, a.count, a.sample_rate);
        if (r != 0 || a.count <= 8000) failures++;
        if (outdir) { char p[512]; snprintf(p, sizeof p, "%s/espeak-%u.wav", outdir, i); write_wav(p, &a); }
        jbv_audio_free(&a);
    }
    const char *fl[] = {"kal", "kal16", "awb", "rms", "slt"};
    for (unsigned i = 0; i < 5; i++) {
        jbv_audio a;
        int r = jbv_flite_synth(fl[i], "Kia ora Charlie, this is Flite.", 1.0f, 1.0f, &a);
        printf("%s flite %-6s r=%d samples=%d rate=%d\n", (r == 0 && a.count > 8000) ? "ok  " : "FAIL",
               fl[i], r, a.count, a.sample_rate);
        if (r != 0 || a.count <= 8000) failures++;
        if (outdir) { char p[512]; snprintf(p, sizeof p, "%s/flite-%s.wav", outdir, fl[i]); write_wav(p, &a); }
        jbv_audio_free(&a);
    }
    printf("%d failure(s)\n", failures);
    return failures ? 1 : 0;
}
