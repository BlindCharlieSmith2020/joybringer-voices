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
    const char *outdir = (argc > 2 && argv[2][0]) ? argv[2] : NULL;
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
                            "en-NZ+Jason2", "en-NZ+jbv-retro-robot", "en-NZ+jbv-retro-arcade", "en-NZ+jbv-retro-pocket"};
    for (unsigned i = 0; i < sizeof voices / sizeof *voices; i++) {
        jbv_audio a;
        int r = jbv_espeak_synth(voices[i], "Kia ora Charlie, fish and chips in Whang\xc4\x81rei.", 175, 50, 50, 0, &a);
        printf("%s espeak %-22s r=%d samples=%d rate=%d\n", (r == 0 && a.count > 8000) ? "ok  " : "FAIL",
               voices[i], r, a.count, a.sample_rate);
        if (r != 0 || a.count <= 8000) failures++;
        if (outdir) { char p[512]; snprintf(p, sizeof p, "%s/espeak-%u.wav", outdir, i); write_wav(p, &a); }
        jbv_audio_free(&a);
    }
    {
        char *ipa = jbv_espeak_ipa("en-US", "Hello Charlie, this is Kokoro.");
        int good = ipa && strlen(ipa) > 10 && strchr(ipa, ',');
        printf("%s ipa: %s\n", good ? "ok  " : "FAIL", ipa ? ipa : "(null)");
        if (!good) failures++;
        jbv_free(ipa);
        jbv_audio r;
        int rc = jbv_espeak_synth("en-NZ+jbv-retro-robot", "Retro robot online.", 175, 50, 50, 0, &r);
        short before = 0, uniq = 0, seen[256]; (void)before;
        if (rc == 0) {
            jbv_retro_crush(r.samples, r.count, r.sample_rate, 8000, 6, 130);
            for (int i = 0; i < r.count; i++) {
                int v = (r.samples[i] >> 10) & 0xff, f = 0;
                for (int k = 0; k < uniq; k++) if (seen[k] == v) { f = 1; break; }
                if (!f && uniq < 255) seen[uniq++] = (short)v;
            }
        }
        printf("%s retro crush: rc=%d levels=%d\n", (rc == 0 && uniq > 2 && uniq <= 70) ? "ok  " : "FAIL", rc, uniq);
        if (!(rc == 0 && uniq > 2 && uniq <= 70)) failures++;
        if (outdir && rc == 0) { char p[512]; snprintf(p, sizeof p, "%s/retro.wav", outdir); write_wav(p, &r); }
        jbv_audio_free(&r);
        jbv_audio k;
        printf("%s kokoro without runtime reports unavailable or works\n",
               (jbv_kokoro_synth("af_heart", "h", 1.0f, &k) <= 0) ? "ok  " : "FAIL");
    }
    {
        /* Māori pronunciation */
        const char *yes[] = {"Whangārei", "Whangarei", "Taupō", "Kaitaia", "Tauranga", "Aotearoa", "kia", "ora", "whānau", "te", "reo", "Ngunguru"};
        const char *no[] = {"where", "orange", "tongue", "Charlie", "welcome", "Wellington", "the", "kite"};
        for (unsigned i = 0; i < sizeof yes / sizeof *yes; i++)
            if (!jbv_maori_is_word(yes[i], (int)strlen(yes[i]))) { printf("FAIL maori word %s\n", yes[i]); failures++; }
        for (unsigned i = 0; i < sizeof no / sizeof *no; i++)
            if (jbv_maori_is_word(no[i], (int)strlen(no[i]))) { printf("FAIL not maori %s\n", no[i]); failures++; }
        printf("ok   maori word detection checked (%u yes, %u no)\n", (unsigned)(sizeof yes / sizeof *yes), (unsigned)(sizeof no / sizeof *no));
        const char *phrase = "Kia ora, welcome to Whangārei, Aotearoa";
        char *rs = jbv_maori_respell(phrase);
        int good = rs && strstr(rs, "Fah-ngah-ray") && strstr(rs, "welcome");
        printf("%s respell: %s\n", good ? "ok  " : "FAIL", rs ? rs : "(null)");
        if (!good) failures++;
        jbv_free(rs);
        char *mixed = jbv_espeak_ipa_mixed("en-GB-x-rp", phrase, 1);
        char *plain = jbv_espeak_ipa_mixed("en-GB-x-rp", phrase, 0);
        good = mixed && plain && strcmp(mixed, plain) != 0 && strstr(mixed, "ŋaː");
        printf("%s mixed ipa: %s\n     plain ipa: %s\n", good ? "ok  " : "FAIL", mixed ? mixed : "", plain ? plain : "");
        if (!good) failures++;
        long long ids[4000];
        int nid = mixed ? jbv_piper_ids(mixed, ids, 4000) : 0;
        printf("%s piper ids: %d\n", nid > 40 ? "ok  " : "FAIL", nid);
        if (nid <= 40) failures++;
        if (argc > 4 && nid > 0) {
            FILE *f = fopen(argv[4], "w");
            for (int i = 0; f && i < nid; i++) fprintf(f, "%lld ", ids[i]);
            if (f) fclose(f);
        }
        jbv_free(mixed);
        jbv_free(plain);
        jbv_audio m1, m0;
        int r1 = jbv_espeak_synth_mixed("en-NZ+Denis4", phrase, 175, 50, 50, 0, 1, &m1);
        int r0 = jbv_espeak_synth_mixed("en-NZ+Denis4", phrase, 175, 50, 50, 0, 0, &m0);
        good = r1 == 0 && r0 == 0 && m1.count > 10000 && m0.count > 10000 && m1.count != m0.count;
        printf("%s espeak maori synth: on=%d samples, off=%d samples\n", good ? "ok  " : "FAIL", m1.count, m0.count);
        if (!good) failures++;
        if (outdir && r1 == 0) { char p[512]; snprintf(p, sizeof p, "%s/maori-espeak.wav", outdir); write_wav(p, &m1); }
        jbv_audio_free(&m1);
        jbv_audio_free(&m0);
        /* Fun tricks used by the Kiwi male/female voices */
        char *sp = jbv_spoonerise("Settings heading");
        char *bw = jbv_reverse_words("Charlie");
        good = sp && bw && strcmp(sp, "Hettings seading") == 0 && strcmp(bw, "eilrahc") == 0;
        printf("%s kiwi tricks: %s / %s\n", good ? "ok  " : "FAIL", sp ? sp : "", bw ? bw : "");
        if (!good) failures++;
        jbv_free(sp);
        jbv_free(bw);
    }
    if (argc > 3 && argv[3][0]) {
        const char *rh[] = {"Slt", "Bdl", "Clb", "Alan", "Ksp", "Dasha-Eng"};
        int init = jbv_rhvoice_init(argv[3]);
        printf("%s rhvoice init=%d\n", init == 0 ? "ok  " : "FAIL", init);
        if (init != 0) failures++;
        for (unsigned i = 0; init == 0 && i < 6; i++) {
            jbv_audio a;
            int r = jbv_rhvoice_synth(rh[i], "Kia ora Charlie. This is RHVoice.", 1.0f, 1.0f, &a);
            printf("%s rhvoice %-10s r=%d samples=%d rate=%d\n", (r == 0 && a.count > 8000) ? "ok  " : "FAIL",
                   rh[i], r, a.count, a.sample_rate);
            if (r != 0 || a.count <= 8000) failures++;
            if (outdir) { char p[512]; snprintf(p, sizeof p, "%s/rhvoice-%s.wav", outdir, rh[i]); write_wav(p, &a); }
            jbv_audio_free(&a);
        }
    }
    {
        const char *langs[] = {"en-GB", "en-US", "de-DE", "es-ES", "fr-FR", "it-IT"};
        int init = jbv_pico_init("ExtraResources/pico");
        printf("%s pico init=%d\n", init == 0 ? "ok  " : "FAIL", init);
        if (init != 0) failures++;
        for (unsigned i = 0; init == 0 && i < 6; i++) {
            jbv_audio a;
            int r = jbv_pico_synth(langs[i], "Hello Charlie, this is Pico.", 1.0f, 1.0f, &a);
            printf("%s pico %-6s r=%d samples=%d rate=%d\n", (r == 0 && a.count > 8000 && a.sample_rate == 16000) ? "ok  " : "FAIL",
                   langs[i], r, a.count, a.sample_rate);
            if (r != 0 || a.count <= 8000) failures++;
            if (outdir) { char p[512]; snprintf(p, sizeof p, "%s/pico-%s.wav", outdir, langs[i]); write_wav(p, &a); }
            jbv_audio_free(&a);
        }
        /* Rate markup: faster should be shorter. */
        if (init == 0) {
            jbv_audio slow, fast;
            int r1 = jbv_pico_synth("en-GB", "Hello Charlie, this is Pico speaking.", 0.7f, 1.0f, &slow);
            int r2 = jbv_pico_synth("en-GB", "Hello Charlie, this is Pico speaking.", 1.8f, 1.2f, &fast);
            int good = r1 == 0 && r2 == 0 && fast.count < slow.count;
            printf("%s pico rate slow=%d fast=%d\n", good ? "ok  " : "FAIL", slow.count, fast.count);
            if (!good) failures++;
            jbv_audio_free(&slow); jbv_audio_free(&fast);
        }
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
