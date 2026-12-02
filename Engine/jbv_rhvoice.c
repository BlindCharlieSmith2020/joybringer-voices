/*
 * RHVoice bridge placeholder. Built without RHVoice unless JBV_HAVE_RHVOICE is
 * defined; then every call reports "not available" and the app falls back.
 * Copyright (C) 2026 Charlie Smith and the JoyBringer Voices contributors.
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#include "jbv_engine.h"

#ifndef JBV_HAVE_RHVOICE
int jbv_rhvoice_init(const char *data_dir) { (void)data_dir; return -1; }
int jbv_rhvoice_synth(const char *voice, const char *text, float rate, float pitch, jbv_audio *out)
{
    (void)voice; (void)text; (void)rate; (void)pitch;
    if (out) { out->samples = 0; out->count = 0; out->sample_rate = 24000; }
    return -1;
}
#endif
