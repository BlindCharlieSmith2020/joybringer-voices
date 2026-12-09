# Runs the Kiwi fp16 model on token ids written by jbv_test (C tokenizer, Māori
# phonemes included) for both speakers. SPDX-License-Identifier: GPL-2.0-or-later
import sys, numpy as np, onnxruntime as ort
model, idfile = sys.argv[1], sys.argv[2]
ids = [int(x) for x in open(idfile).read().split()]
assert len(ids) > 20, "too few ids"
s = ort.InferenceSession(model)
x = np.array([ids], dtype=np.int64)
for sid, name in ((42, "Kiwi p335"), (25, "Kiwi Bloke p374")):
    o = s.run(None, {"input": x, "input_lengths": np.array([x.shape[1]], dtype=np.int64),
                     "scales": np.array([0.333, 1.0, 0.5], dtype=np.float32),
                     "sid": np.array([sid], dtype=np.int64)})[0].flatten()
    secs = o.size / 22050
    print(f"ok   {name}: {secs:.2f} s of audio, peak {np.abs(o).max():.2f}")
    assert secs > 1.5 and np.isfinite(o).all() and np.abs(o).max() > 0.05
