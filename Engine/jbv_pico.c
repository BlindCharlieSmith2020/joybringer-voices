/* SVOX Pico adapter (Apache-2.0 engine; see NOTICE.txt).
 * SPDX-License-Identifier: GPL-2.0-or-later */
#include "jbv_engine.h"
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

#ifdef JBV_HAVE_PICO
#include "picoapi.h"
#include "picodefs.h"

static void *g_mem = NULL;
static pico_System g_sys = NULL;
static char g_dir[1024] = "";
static pico_Resource g_res[12];
static int g_nres = 0;
static char g_voices[8][16];
static int g_nvoices = 0;

static const struct { const char *lang, *ta, *sg; } kLangs[] = {
    {"en-GB", "en-GB_ta.bin", "en-GB_kh0_sg.bin"},
    {"en-US", "en-US_ta.bin", "en-US_lh0_sg.bin"},
    {"de-DE", "de-DE_ta.bin", "de-DE_gl0_sg.bin"},
    {"es-ES", "es-ES_ta.bin", "es-ES_zl0_sg.bin"},
    {"fr-FR", "fr-FR_ta.bin", "fr-FR_nk0_sg.bin"},
    {"it-IT", "it-IT_ta.bin", "it-IT_cm0_sg.bin"},
};

int jbv_pico_init(const char *data_dir)
{
    if (g_sys) return 0;
    if (!data_dir || !data_dir[0]) return -1;
    snprintf(g_dir, sizeof g_dir, "%s", data_dir);
    const pico_Uint32 memsize = 16 * 1024 * 1024;
    g_mem = malloc(memsize);
    if (!g_mem) return -2;
    if (pico_initialize(g_mem, memsize, &g_sys) != PICO_OK) return -3;
    return 0;
}

static int ensure_voice(const char *lang)
{
    for (int i = 0; i < g_nvoices; i++)
        if (strcmp(g_voices[i], lang) == 0) return 0;
    const void *found = NULL;
    int idx = -1;
    for (unsigned i = 0; i < sizeof kLangs / sizeof *kLangs; i++)
        if (strcmp(kLangs[i].lang, lang) == 0) { idx = (int)i; found = &kLangs[i]; break; }
    if (!found || g_nvoices >= 8 || g_nres > 10) return -1;
    char path[1200];
    pico_Resource ta = NULL, sg = NULL;
    pico_Retstring name;
    snprintf(path, sizeof path, "%s/%s", g_dir, kLangs[idx].ta);
    if (pico_loadResource(g_sys, (const pico_Char *)path, &ta) != PICO_OK) return -2;
    snprintf(path, sizeof path, "%s/%s", g_dir, kLangs[idx].sg);
    if (pico_loadResource(g_sys, (const pico_Char *)path, &sg) != PICO_OK) return -3;
    g_res[g_nres++] = ta; g_res[g_nres++] = sg;
    if (pico_createVoiceDefinition(g_sys, (const pico_Char *)lang) != PICO_OK) return -4;
    if (pico_getResourceName(g_sys, ta, name) != PICO_OK) return -5;
    if (pico_addResourceToVoiceDefinition(g_sys, (const pico_Char *)lang,
                                          (const pico_Char *)name) != PICO_OK) return -6;
    if (pico_getResourceName(g_sys, sg, name) != PICO_OK) return -7;
    if (pico_addResourceToVoiceDefinition(g_sys, (const pico_Char *)lang,
                                          (const pico_Char *)name) != PICO_OK) return -8;
    snprintf(g_voices[g_nvoices++], 16, "%s", lang);
    return 0;
}

int jbv_pico_synth(const char *lang, const char *utf8_text, float rate, float pitch,
                   jbv_audio *out)
{
    out->samples = NULL; out->count = 0; out->sample_rate = 16000;
    if (!g_sys || !lang || !utf8_text) return -1;
    if (ensure_voice(lang) != 0) return -2;
    pico_Engine eng = NULL;
    if (pico_newEngine(g_sys, (const pico_Char *)lang, &eng) != PICO_OK) return -3;

    /* Wrap in Pico markup for rate/pitch; strip angle brackets from text so
     * user text cannot inject markup. Levels are percentages of normal. */
    int speed = (int)(rate * 100.0f + 0.5f);
    if (speed < 25) speed = 25; if (speed > 400) speed = 400;
    int pit = (int)(pitch * 100.0f + 0.5f);
    if (pit < 50) pit = 50; if (pit > 200) pit = 200;
    size_t tlen = strlen(utf8_text);
    char *marked = malloc(tlen + 128);
    if (!marked) { pico_disposeEngine(g_sys, &eng); return -4; }
    char *w = marked;
    w += sprintf(w, "<speed level=\"%d\"><pitch level=\"%d\">", speed, pit);
    for (size_t i = 0; i < tlen; i++) {
        char c = utf8_text[i];
        *w++ = (c == '<' || c == '>') ? ' ' : c;
    }
    w += sprintf(w, "</pitch></speed>");
    *w = '\0';

    int cap = 16000 * 4, count = 0;
    short *samples = malloc((size_t)cap * sizeof(short));
    if (!samples) { free(marked); pico_disposeEngine(g_sys, &eng); return -5; }

    /* Feed in chunks, draining audio after each chunk (cancellation happens
     * at utterance level in the renderer, as with the other engines). */
    size_t total = strlen(marked), sent = 0;
    int status = 0;
    while (sent < total) {
        pico_Int16 put = 0;
        size_t chunk = total - sent;
        if (chunk > 512) chunk = 512;
        /* Do not split a UTF-8 sequence. */
        while (chunk > 1 && sent + chunk < total &&
               (marked[sent + chunk] & 0xC0) == 0x80) chunk--;
        pico_Status st = pico_putTextUtf8(eng, (const pico_Char *)(marked + sent),
                                          (pico_Int16)chunk, &put);
        if (st != PICO_OK || put <= 0) { status = -6; break; }
        sent += (size_t)put;
        for (;;) {
            char buf[4096];
            pico_Int16 got = 0, type = 0;
            st = pico_getData(eng, buf, sizeof buf, &got, &type);
            if (got > 0 && type == PICO_DATA_PCM_16BIT) {
                int n = got / 2;
                if (count + n > cap) {
                    while (count + n > cap) cap *= 2;
                    short *grown = realloc(samples, (size_t)cap * sizeof(short));
                    if (!grown) { status = -7; break; }
                    samples = grown;
                }
                memcpy(samples + count, buf, (size_t)n * 2);
                count += n;
            }
            if (st == PICO_STEP_IDLE) break;
            if (st != PICO_STEP_BUSY) { status = -8; break; }
            if (got == 0 && sent < total) break; /* need more text */
        }
        if (status) break;
    }
    /* Final drain. */
    if (!status) {
        pico_Int16 put = 0;
        pico_putTextUtf8(eng, (const pico_Char *)"", 1, &put);
        for (;;) {
            char buf[4096];
            pico_Int16 got = 0, type = 0;
            pico_Status st = pico_getData(eng, buf, sizeof buf, &got, &type);
            if (got > 0 && type == PICO_DATA_PCM_16BIT) {
                int n = got / 2;
                if (count + n > cap) {
                    while (count + n > cap) cap *= 2;
                    short *grown = realloc(samples, (size_t)cap * sizeof(short));
                    if (!grown) { status = -7; break; }
                    samples = grown;
                }
                memcpy(samples + count, buf, (size_t)n * 2);
                count += n;
            }
            if (st == PICO_STEP_IDLE) break;
            if (st != PICO_STEP_BUSY) { status = -8; break; }
        }
    }
    free(marked);
    pico_disposeEngine(g_sys, &eng);
    if (status || count == 0) { free(samples); return status ? status : -9; }
    out->samples = samples; out->count = count; out->sample_rate = 16000;
    return 0;
}
#else
int jbv_pico_init(const char *data_dir) { (void)data_dir; return -1; }
int jbv_pico_synth(const char *lang, const char *utf8_text, float rate, float pitch,
                   jbv_audio *out)
{
    (void)lang; (void)utf8_text; (void)rate; (void)pitch;
    out->samples = NULL; out->count = 0; out->sample_rate = 0;
    return -1;
}
#endif
