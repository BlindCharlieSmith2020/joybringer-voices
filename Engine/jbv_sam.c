/*
 * JoyBringer SAM adapter.
 *
 * The bundled core is the compact C adaptation of Software Automatic Mouth
 * used by the SAM NVDA add-on source supplied for this project. SAM's
 * historical/reverse-engineered provenance is recorded in SAM-NOTICE.md.
 * This adapter owns the public JoyBringer ABI and converts SAM's unsigned
 * 8-bit mono stream to signed 16-bit PCM.
 */
#include "include/jbv_engine.h"
#include "sam/sam.h"
#include "sam/reciter.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

extern int debug;
extern char *buffer;
extern int bufferpos;
void ResetOutputTiming(void);
void DisableSingmode(void);

int debug = 0;

static int sam_clampi(int v, int lo, int hi)
{
    return v < lo ? lo : (v > hi ? hi : v);
}

static int sam_prepare_text(const char *text, char *dst, size_t cap)
{
    if (!text || !dst || cap < 3) return -1;
    size_t n = strlen(text);
    if (n > cap - 3) n = cap - 3;
    for (size_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)text[i];
        dst[i] = (char)toupper(c);
    }
    dst[n++] = '[';
    dst[n] = '\0';
    return TextToPhonemes((unsigned char *)dst) ? 0 : -1;
}

int jbv_sam_synth(const char *utf8_text, int pitch, int speed, int mouth, int throat,
                  int singmode, int inflection, jbv_audio *out)
{
    (void)inflection;
    if (!out) return -1;
    out->samples = NULL;
    out->count = 0;
    out->sample_rate = 22050;
    if (!utf8_text || !*utf8_text) return -2;

    char input[256];
    if (sam_prepare_text(utf8_text, input, sizeof(input)) != 0) return -3;
    SetInput(input);
    SetPitch((unsigned char)sam_clampi(pitch, 0, 255));
    SetSpeed((unsigned char)sam_clampi(speed, 1, 255));
    SetMouth((unsigned char)sam_clampi(mouth, 0, 255));
    SetThroat((unsigned char)sam_clampi(throat, 0, 255));
    if (singmode) EnableSingmode(); else DisableSingmode();
    ResetOutputTiming();
    if (!SAMMain() || !buffer || bufferpos <= 0) return -4;

    int count = bufferpos / 50;
    if (count <= 0) return -5;
    short *pcm = (short *)malloc((size_t)count * sizeof(short));
    if (!pcm) return -6;
    for (int i = 0; i < count; i++)
        pcm[i] = (short)(((unsigned char)buffer[i] - 128) * 256);
    out->samples = pcm;
    out->count = count;
    return 0;
}
