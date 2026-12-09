/*
 * Māori word detection and English respelling for JoyBringer Voices.
 * Written from scratch for this app.
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#include "jbv_engine.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

/* Common words and place names, lower case, with macrons where used. */
static const char *const k_words[] = {
    "aotearoa", "kia", "ora", "kia ora", "whānau", "whanau", "te", "reo", "māori", "maori",
    "whangārei", "whangarei", "taupō", "taupo", "kaitaia", "kaitāia", "tauranga", "rotorua",
    "whanganui", "wanganui", "whakatāne", "whakatane", "whitianga", "hokianga", "kerikeri",
    "paihia", "waitangi", "ōkaihau", "okaihau", "kaikohe", "kawakawa", "mangawhai", "ruakākā",
    "ruakaka", "waipu", "waipū", "dargaville", "hikurangi", "ngunguru", "tūtūkākā", "tutukaka",
    "onerahi", "kamo", "tikipunga", "maunu", "raumanga", "otaika", "parua", "pātaua", "pataua",
    "tāmaki", "tamaki", "makaurau", "ōtautahi", "otautahi", "pōneke", "poneke", "te whanganui-a-tara",
    "kirikiriroa", "ōtepoti", "otepoti", "waikato", "taranaki", "manawatū", "manawatu", "wairarapa",
    "kaikōura", "kaikoura", "aoraki", "rakiura", "te ika-a-māui", "te waipounamu", "waipounamu",
    "papatoetoe", "ōtāhuhu", "otahuhu", "onehunga", "takapuna", "mangere", "māngere", "manukau",
    "pukekohe", "papakura", "matamata", "te awamutu", "awamutu", "tokoroa", "tūrangi", "turangi",
    "taumarunui", "ōhakune", "ohakune", "whakapapa", "ruapehu", "tongariro", "ngāuruhoe",
    "ngauruhoe", "tairāwhiti", "tairawhiti", "gisborne", "heretaunga", "ahuriri", "whakaari",
    "kaitiaki", "kaitiakitanga", "manaakitanga", "whanaungatanga", "aroha", "mana", "tapu", "noa",
    "marae", "hapū", "hapu", "iwi", "hui", "hangi", "hāngī", "kai", "koha", "kōrero", "korero",
    "mahi", "mōrena", "morena", "tēnā", "tena", "koe", "kōrua", "koutou", "haere", "mai", "rā",
    "nau", "mai", "ka", "kite", "anō", "ano", "pai", "kei", "te", "pēhea", "pehea", "kua", "tino",
    "tamariki", "mokopuna", "kuia", "koro", "kaumātua", "kaumatua", "pākehā", "pakeha", "tangata",
    "whenua", "tangata whenua", "moana", "maunga", "awa", "roto", "wai", "whare", "wharenui",
    "kura", "kōhanga", "kohanga", "wānanga", "wananga", "haka", "waiata", "poi", "pōwhiri",
    "powhiri", "karakia", "mihi", "pepeha", "whakapapa", "kaupapa", "tikanga", "taonga", "pounamu",
    "kiwi", "tūī", "tui", "kererū", "kereru", "pūkeko", "pukeko", "kea", "kākā", "kaka", "kākāpō",
    "kakapo", "ruru", "weka", "tuatara", "pōhutukawa", "pohutukawa", "kōwhai", "kowhai", "rimu",
    "tōtara", "totara", "kauri", "harakeke", "puha", "kūmara", "kumara", "pāua", "paua", "tuna",
    "matariki", "puanga", "waitangi", "rangatira", "ariki", "tohunga", "wairua", "mauri", "hauora",
    "kia kaha", "kaha", "ka pai", "kia pai", "hei konā", "kona", "āe", "ae", "kāo", "kao",
};

/* English words that happen to fit Māori spelling rules. */
static const char *const k_stop[] = {
    "where", "whine", "whee", "whoa", "whore", "whinge", "range", "mange", "tinge", "hinge",
    "tongue", "orange", "mango", "tango", "hamilton", "gisborne", "dargaville", "wanganui",
    "a", "to", "no", "he", "we", "me", "i", "a", "ha", "oh", "or", "on", "an", "in", "at",
    "it", "up", "am", "are", "here", "hero", "were", "more", "tone", "tune", "note", "mote",
    "hate", "mate", "rate", "rake", "make", "take", "wake", "nature", "mature", "mine", "nine",
    "wine", "pine", "tire", "hire", "wire", "kite", "mite", "rite", "home", "hope", "rope",
    "tore", "pore", "wore", "more", "none", "tea", "pea", "pie", "tie", "toe", "woe", "hoe",
};

static int in_list(const char *w, const char *const *list, size_t n)
{
    for (size_t i = 0; i < n; i++) if (strcmp(w, list[i]) == 0) return 1;
    return 0;
}

/* Lower-case one UTF-8 word, mapping capital macron vowels too. */
static void lower_word(const char *w, int nb, char *out, int cap)
{
    int k = 0;
    for (int i = 0; i < nb && k + 3 < cap; ) {
        unsigned char c = (unsigned char)w[i];
        if (c == 0xC4 || c == 0xC5) {
            unsigned char d = (unsigned char)w[i + 1];
            /* Ā U+0100 Ē U+0112 Ī U+012A Ō U+014C Ū U+016A: lower = +1 */
            unsigned cp = ((c & 0x1Fu) << 6) | (d & 0x3Fu);
            if (cp == 0x100 || cp == 0x112 || cp == 0x12A || cp == 0x14C || cp == 0x16A) cp++;
            out[k++] = (char)(0xC0 | (cp >> 6));
            out[k++] = (char)(0x80 | (cp & 0x3F));
            i += 2;
        } else {
            out[k++] = (char)tolower(c);
            i++;
        }
    }
    out[k] = 0;
}

/* Parse lower-case word into Māori syllables. Returns syllable count, 0 if not valid. */
static int syllables(const char *w, int *has_macron, int *has_digraph)
{
    int n = 0;
    const unsigned char *p = (const unsigned char *)w;
    *has_macron = 0; *has_digraph = 0;
    while (*p) {
        if (*p == '-') { p++; continue; }
        if (p[0] == 'w' && p[1] == 'h') { p += 2; *has_digraph = 1; }
        else if (p[0] == 'n' && p[1] == 'g') { p += 2; *has_digraph = 1; }
        else if (strchr("hkmnprtw", *p) && *p) p++;
        int v = 0;
        while (*p) {
            if (strchr("aeiou", *p) && *p) { p++; v++; continue; }
            if (p[0] == 0xC4 || p[0] == 0xC5) {
                unsigned cp = ((p[0] & 0x1Fu) << 6) | (p[1] & 0x3Fu);
                if (cp == 0x101 || cp == 0x113 || cp == 0x12B || cp == 0x14D || cp == 0x16B) {
                    p += 2; v++; *has_macron = 1; continue;
                }
            }
            break;
        }
        if (!v) return 0;
        n++;
    }
    return n;
}

int jbv_maori_is_word(const char *word, int nbytes)
{
    char w[128];
    if (!word || nbytes <= 0 || nbytes > 100) return 0;
    lower_word(word, nbytes, w, sizeof w);
    if (in_list(w, k_stop, sizeof k_stop / sizeof k_stop[0])) {
        /* Ambiguous short words count only if they carry a macron. */
        int m, d;
        return syllables(w, &m, &d) > 0 && m;
    }
    if (in_list(w, k_words, sizeof k_words / sizeof k_words[0])) return 1;
    int m, d;
    int n = syllables(w, &m, &d);
    if (!n) return 0;
    if (m) return 1;
    return d && n >= 2;
}

static int is_word_byte(unsigned char c)
{
    return isalpha(c) || c >= 0x80 || c == '-' || c == '\'';
}

/* Find the extent of the next word starting at or after *pos. */
static int next_word(const char *t, int *pos, int *start, int *len)
{
    int i = *pos;
    while (t[i] && !is_word_byte((unsigned char)t[i])) i++;
    if (!t[i]) return 0;
    *start = i;
    while (t[i] && is_word_byte((unsigned char)t[i])) i++;
    *len = i - *start;
    *pos = i;
    return 1;
}

int jbv_maori_runs(const char *text, int *starts, int *lens, int *is_maori, int max)
{
    if (!text || max <= 0) return 0;
    int n = 0, pos = 0, ws, wl, cur = -1, run_start = 0;
    int total = (int)strlen(text);
    while (next_word(text, &pos, &ws, &wl)) {
        int m = jbv_maori_is_word(text + ws, wl);
        /* Two-word phrases from the list, e.g. "kia ora". */
        if (cur == -1) { cur = m; continue; }
        if (m != cur) {
            if (n + 1 >= max) break;
            starts[n] = run_start; lens[n] = ws - run_start; is_maori[n] = cur; n++;
            run_start = ws; cur = m;
        }
    }
    if (cur == -1) cur = 0;
    starts[n] = run_start; lens[n] = total - run_start; is_maori[n] = cur; n++;
    return n;
}

static void put(char **o, size_t *n, size_t *cap, const char *s, size_t len)
{
    if (*n + len + 1 > *cap) {
        size_t c = (*cap + len + 1) * 2;
        char *g = (char *)realloc(*o, c);
        if (!g) return;
        *o = g; *cap = c;
    }
    memcpy(*o + *n, s, len);
    *n += len;
    (*o)[*n] = 0;
}

/* English-friendly respelling of one Māori word: Whangārei -> fah-ngah-ray. */
static void respell_word(const char *w, char **o, size_t *n, size_t *cap, int capital)
{
    char low[128];
    lower_word(w, (int)strlen(w), low, sizeof low);
    const unsigned char *p = (const unsigned char *)low;
    char buf[400];
    size_t k = 0;
    int first = 1;
    while (*p && k + 12 < sizeof buf) {
        if (*p == '-' || *p == '\'') { p++; continue; }
        if (!first) buf[k++] = '-';
        first = 0;
        if (p[0] == 'w' && p[1] == 'h') { buf[k++] = 'f'; p += 2; }
        else if (p[0] == 'n' && p[1] == 'g') { buf[k++] = 'n'; buf[k++] = 'g'; p += 2; }
        else if (*p && strchr("hkmnprtw", *p)) buf[k++] = (char)*p++;
        /* vowels: read up to two for diphthongs */
        char v[2]; int nv = 0;
        while (*p && nv < 2) {
            char c = 0;
            if (strchr("aeiou", *p)) { c = (char)*p; p++; }
            else if (p[0] == 0xC4 || p[0] == 0xC5) {
                unsigned cp = ((p[0] & 0x1Fu) << 6) | (p[1] & 0x3Fu);
                c = cp == 0x101 ? 'a' : cp == 0x113 ? 'e' : cp == 0x12B ? 'i' : cp == 0x14D ? 'o' : cp == 0x16B ? 'u' : 0;
                if (c) p += 2;
            }
            if (!c) break;
            v[nv++] = c;
        }
        const char *s = "";
        if (nv == 2) {
            if ((v[0] == 'a' && v[1] == 'i') || (v[0] == 'a' && v[1] == 'e')) s = "eye";
            else if (v[0] == 'a' && v[1] == 'u') s = "oh";
            else if (v[0] == 'a' && v[1] == 'o') s = "ow";
            else if (v[0] == 'e' && v[1] == 'i') s = "ay";
            else if (v[0] == 'o' && v[1] == 'u') s = "oh";
            else if (v[0] == 'o' && v[1] == 'i') s = "oy";
            else { /* not a diphthong: give the second vowel its own syllable */
                p -= 1; while (p > (const unsigned char *)low && (*p & 0xC0) == 0x80) p--;
                nv = 1;
            }
        }
        if (nv == 1) s = v[0] == 'a' ? "ah" : v[0] == 'e' ? "eh" : v[0] == 'i' ? "ee" : v[0] == 'o' ? "aw" : "oo";
        size_t sl = strlen(s);
        memcpy(buf + k, s, sl); k += sl;
        if (nv == 0 && *p) p++; /* safety: skip unexpected byte */
    }
    buf[k] = 0;
    if (capital && k) buf[0] = (char)toupper((unsigned char)buf[0]);
    put(o, n, cap, buf, k);
}

char *jbv_maori_respell(const char *text)
{
    if (!text) return NULL;
    size_t cap = strlen(text) * 3 + 32, n = 0;
    char *o = (char *)malloc(cap);
    if (!o) return NULL;
    o[0] = 0;
    int pos = 0, last = 0, ws, wl;
    while (next_word(text, &pos, &ws, &wl)) {
        put(&o, &n, &cap, text + last, (size_t)(ws - last));
        char w[128];
        if (wl < (int)sizeof w && jbv_maori_is_word(text + ws, wl)) {
            memcpy(w, text + ws, (size_t)wl); w[wl] = 0;
            respell_word(w, &o, &n, &cap, isupper((unsigned char)text[ws]) || (unsigned char)text[ws] == 0xC4);
        } else {
            put(&o, &n, &cap, text + ws, (size_t)wl);
        }
        last = pos;
    }
    put(&o, &n, &cap, text + last, strlen(text + last));
    return o;
}
