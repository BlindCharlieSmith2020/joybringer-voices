/*
 * JoyBringer Voices text tricks: Spoonerbot and Backwards Spelled.
 *
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#include "jbv_engine.h"

#include <stdlib.h>
#include <string.h>

static int is_ascii_alpha(unsigned char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }
static int is_word_byte(unsigned char c) { return is_ascii_alpha(c) || c >= 0x80; }
static unsigned char lower(unsigned char c) { return (c >= 'A' && c <= 'Z') ? (unsigned char)(c + 32) : c; }
static unsigned char upper(unsigned char c) { return (c >= 'a' && c <= 'z') ? (unsigned char)(c - 32) : c; }
static int is_vowel(unsigned char c)
{
    c = lower(c);
    return c == 'a' || c == 'e' || c == 'i' || c == 'o' || c == 'u';
}

typedef struct {
    int start;  /* byte offset in source */
    int len;    /* byte length */
    int onset;  /* byte length of initial consonant cluster */
    int eligible;
} word_t;

/* Length in bytes of the leading consonant cluster, or -1 if the word has
 * no vowel to keep after it. "y" counts as a consonant only at the start. */
static int onset_len(const char *w, int len)
{
    int i = 0;
    while (i < len) {
        unsigned char c = (unsigned char)w[i];
        if (!is_ascii_alpha(c)) return -1; /* stop at accented letters etc. */
        if (is_vowel(c)) break;
        if (lower(c) == 'y' && i > 0) break;
        i++;
    }
    if (i >= len) return -1;
    /* Keep "qu" together, as in "queen". */
    if (i > 0 && lower((unsigned char)w[i - 1]) == 'q' && lower((unsigned char)w[i]) == 'u' && i + 1 < len)
        i++;
    return i;
}

static int all_caps(const char *w, int len)
{
    int letters = 0;
    for (int i = 0; i < len; i++) {
        unsigned char c = (unsigned char)w[i];
        if (c >= 'a' && c <= 'z') return 0;
        if (c >= 'A' && c <= 'Z') letters++;
    }
    return letters > 1;
}

/* Write onset of b + rest of a, with a's capitalisation pattern. */
static int build_swapped(char *dst, const char *a, const word_t *wa, const char *b, const word_t *wb)
{
    const char *aw = a + wa->start;
    const char *bw = b + wb->start;
    int n = 0;
    for (int i = 0; i < wb->onset; i++) dst[n++] = (char)lower((unsigned char)bw[i]);
    for (int i = wa->onset; i < wa->len; i++) dst[n++] = aw[i];
    if (all_caps(aw, wa->len)) {
        for (int i = 0; i < n; i++) dst[i] = (char)upper((unsigned char)dst[i]);
    } else {
        int cap = aw[0] >= 'A' && aw[0] <= 'Z';
        for (int i = 0; i < n; i++) dst[i] = (char)lower((unsigned char)dst[i]);
        if (cap) dst[0] = (char)upper((unsigned char)dst[0]);
        /* keep any capitals from a's rest beyond the first letter (e.g. "McDonald") */
        for (int i = wa->onset, k = wb->onset; i < wa->len; i++, k++)
            if (k > 0 && aw[i] >= 'A' && aw[i] <= 'Z') dst[k] = aw[i];
    }
    return n;
}

static int is_break_punct(unsigned char c)
{
    return c == '.' || c == ',' || c == '!' || c == '?' || c == ';' || c == ':' || c == '\n' ||
           c == '(' || c == ')' || c == '"';
}

char *jbv_spoonerise(const char *text)
{
    if (!text) text = "";
    int len = (int)strlen(text);
    word_t *words = (word_t *)calloc((size_t)len + 1, sizeof(word_t));
    int *brk_before = (int *)calloc((size_t)len + 1, sizeof(int));
    char *out = (char *)malloc((size_t)len * 2 + 8);
    if (!words || !brk_before || !out) {
        free(words); free(brk_before); free(out);
        return NULL;
    }
    int nw = 0, seen_break = 0;
    for (int i = 0; i < len;) {
        unsigned char c = (unsigned char)text[i];
        if (is_word_byte(c)) {
            int s = i;
            while (i < len && (is_word_byte((unsigned char)text[i]) ||
                               (text[i] == '\'' && i + 1 < len && is_word_byte((unsigned char)text[i + 1]))))
                i++;
            words[nw].start = s;
            words[nw].len = i - s;
            int o = onset_len(text + s, i - s);
            words[nw].onset = o < 0 ? 0 : o;
            words[nw].eligible = o >= 0 && (i - s) >= 2;
            brk_before[nw] = seen_break;
            seen_break = 0;
            nw++;
        } else {
            if (is_break_punct(c) || (c >= '0' && c <= '9')) seen_break = 1;
            i++;
        }
    }

    /* Decide pairs: consecutive eligible words, not across punctuation. */
    int *partner = (int *)malloc(((size_t)nw + 1) * sizeof(int));
    if (!partner) { free(words); free(brk_before); free(out); return NULL; }
    for (int i = 0; i < nw; i++) partner[i] = -1;
    for (int i = 0; i + 1 < nw;) {
        if (words[i].eligible && words[i + 1].eligible && !brk_before[i + 1]) {
            const char *a = text + words[i].start, *b = text + words[i + 1].start;
            int same = words[i].onset == words[i + 1].onset;
            for (int k = 0; same && k < words[i].onset; k++)
                if (lower((unsigned char)a[k]) != lower((unsigned char)b[k])) same = 0;
            if (!same) {
                partner[i] = i + 1;
                partner[i + 1] = i;
                i += 2;
                continue;
            }
        }
        i++;
    }

    int o = 0, wi = 0;
    for (int i = 0; i < len;) {
        if (wi < nw && i == words[wi].start) {
            if (partner[wi] >= 0) {
                o += build_swapped(out + o, text, &words[wi], text, &words[partner[wi]]);
            } else {
                memcpy(out + o, text + i, (size_t)words[wi].len);
                o += words[wi].len;
            }
            i += words[wi].len;
            wi++;
        } else {
            out[o++] = text[i++];
        }
    }
    out[o] = 0;
    free(partner);
    free(words);
    free(brk_before);
    return out;
}

static int utf8_len(unsigned char c)
{
    if (c < 0x80) return 1;
    if ((c & 0xE0) == 0xC0) return 2;
    if ((c & 0xF0) == 0xE0) return 3;
    if ((c & 0xF8) == 0xF0) return 4;
    return 1;
}

char *jbv_reverse_words(const char *text)
{
    if (!text) text = "";
    int len = (int)strlen(text);
    char *out = (char *)malloc((size_t)len + 1);
    if (!out) return NULL;
    int i = 0;
    while (i < len) {
        unsigned char c = (unsigned char)text[i];
        if (!is_word_byte(c)) {
            out[i] = text[i];
            i++;
            continue;
        }
        int s = i;
        while (i < len && (is_word_byte((unsigned char)text[i]) ||
                           (text[i] == '\'' && i + 1 < len && is_word_byte((unsigned char)text[i + 1]))))
            i++;
        /* copy code points of text[s..i) in reverse order */
        int w = i; /* write end position */
        int p = s;
        while (p < i) {
            int cl = utf8_len((unsigned char)text[p]);
            if (p + cl > i) cl = i - p;
            w -= cl;
            for (int k = 0; k < cl; k++) out[w + k] = (char)lower((unsigned char)text[p + k]);
            p += cl;
        }
    }
    out[len] = 0;
    return out;
}
