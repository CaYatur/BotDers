"""Tiny-Voca: uygulamanın kural tabanlı ses birimlerini modelin kendi eSpeak ön ucuyla karşılaştırır.

Kullanım: python3 tinyvoca_ref.py <tiny_voca kod klasörünün üstü> <model.onnx> <çıktı klasörü>
Çıktı klasöründeki tinyvoca_g2p.jsonl (Dart testinin yazdığı) okunur; her cümle için fark yazılır.
eSpeak birimleriyle de birkaç cümle seslendirilir (tinyvoca_espeak_*.wav), kulakla/Whisper ile kıyas için.
"""
import json, os, sys, wave

import numpy as np

sys.path.insert(0, sys.argv[1])
from tiny_voca import text as tv  # noqa: E402


def lev(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        prev, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            prev, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, prev + (x != y))
    return d[-1]


out = sys.argv[3]
rows = [json.loads(l) for l in open(os.path.join(out, "tinyvoca_g2p.jsonl"), encoding="utf-8") if l.strip()]
tot = err = st_ok = st_all = same = 0
for r in rows:
    ref = tv.phonemize(r["text"])
    a, b = list(ref.symbols), r["symbols"]
    e = lev(a, b)
    tot += len(a); err += e
    if a == b:
        same += 1
        st_all += 1; st_ok += int(list(ref.stress) == r["stress"])
    flag = "AYNI" if a == b else f"FARK {e}"
    print(f"{flag:8} {r['text']}")
    if a != b or list(ref.stress) != r["stress"]:
        mark = lambda s, t: " ".join(("ˈ" if v else "") + x for x, v in zip(s, t))
        print("   eSpeak:", mark(a, ref.stress))
        print("   uygulama:", mark(b, r["stress"]))
print(f"\nToplam: {same}/{len(rows)} cümle birebir, birim hatası %{100 * err / max(tot, 1):.1f}, "
      f"birimi aynı cümlelerde vurgu {st_ok}/{st_all}")

import onnxruntime as ort  # noqa: E402

s = ort.InferenceSession(sys.argv[2], providers=["CPUExecutionProvider"])
texts = ["Merhaba, ben İZCAN. Bugün ilk dersimiz matematik.", "Teneffüs 09.55 te bitiyor, sınıfa dönmeyi unutmayın!",
         "Sence gökyüzü neden mavi görünüyor?"]
for voice, name in ((0, "erkek"), (1, "kadin")):
    for i, t in enumerate(texts):
        p = tv.phonemize(t)
        o = s.run(None, {"tokens": np.array([p.ids], np.int64), "stress": np.array([p.stress], np.int64),
                         "voice": np.array([voice], np.int64), "speed": np.array([1.0], np.float32),
                         "pitch_shift": np.array([0.0], np.float32), "pitch_range": np.array([1.0], np.float32)})
        a = o[0].reshape(-1)
        a = a * min(1.0, 0.99 / max(1e-9, float(np.abs(a).max())))
        with wave.open(os.path.join(out, f"tinyvoca_espeak_{name}_{i}.wav"), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000)
            w.writeframes((np.clip(a, -1, 1) * 32767).astype("<i2").tobytes())
