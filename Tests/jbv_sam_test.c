/*
 * Host smoke test for the native SAM adapter.
 * Build against the SAM objects emitted by scripts/build-engine.sh, or use
 * the small standalone command shown in the repository development notes.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "jbv_engine.h"

static int render(const char *text, int pitch, int speed, int mouth, int throat,
                  short **samples, int *count)
{
    jbv_audio a = {0};
    int status = jbv_sam_synth(text, pitch, speed, mouth, throat, 0, 50, &a);
    if (status != 0 || a.sample_rate != 22050 || a.count <= 0 || !a.samples)
        return -1;
    *samples = a.samples;
    *count = a.count;
    return 0;
}

int main(void)
{
    short *a = NULL, *b = NULL, *c = NULL, *fast = NULL, *slow = NULL;
    int an = 0, bn = 0, cn = 0, fastn = 0, slown = 0;
    if (render("Hello world.", 64, 72, 128, 128, &a, &an) != 0) return 1;
    if (render("Hello world.", 64, 72, 128, 128, &b, &bn) != 0) return 2;
    if (an != bn || memcmp(a, b, (size_t)an * sizeof(short)) != 0) return 3;
    if (render("Hello world.", 60, 92, 190, 190, &c, &cn) != 0) return 4;
    if (an == cn && memcmp(a, c, (size_t)an * sizeof(short)) == 0) return 5;
    if (render("Hello world.", 64, 32, 128, 128, &fast, &fastn) != 0) return 6;
    if (render("Hello world.", 64, 96, 128, 128, &slow, &slown) != 0) return 7;
    if (fastn >= slown) return 8;
    free(a);
    free(b);
    free(c);
    free(fast);
    free(slow);
    return 0;
}
