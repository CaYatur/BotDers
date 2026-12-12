"""EMA ailesi sesleri için Python başvuru uygulaması (onnxruntime + numpy).

Uygulamadaki Dart motorunun ürettiği sesi, aynı harfler, aynı zaman çizelgesi ve aynı gürültüyle
Python'da yeniden üretir ve karşılaştırır. Yalnızca geliştirme ve CI denemesi içindir.

Kullanım: python3 tools/ema_ref.py MODELLER_KLASÖRÜ ÇIKTI_KLASÖRÜ
"""
import math
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort

LATENT, HOP = 64, 1920


class Noise:
    def __init__(self, seed):
        self.a = seed & 0xFFFFFFFF
        self.spare = None

    def uniform(self):
        self.a = (self.a + 0x6D2B79F5) & 0xFFFFFFFF
        t = self.a
        t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF
        t ^= (t + (((t ^ (t >> 7)) * (t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
        return (((t ^ (t >> 14)) & 0xFFFFFFFF) + 1) / 4294967297

    def next(self):
        if self.spare is not None:
            s, self.spare = self.spare, None
            return s
        u1, u2 = self.uniform(), self.uniform()
        r = math.sqrt(-2 * math.log(u1))
        self.spare = r * math.sin(2 * math.pi * u2)
        return r * math.cos(2 * math.pi * u2)

    def fill(self, n):
        return np.array([self.next() for _ in range(n)], dtype=np.float32)


def words(n_letters, ids, space_id=2):
    starts = [i for i in range(n_letters) if ids[i] != space_id and (i == 0 or ids[i - 1] == space_id)] or [0]
    bounds = [0, *starts[1:], n_letters]
    cw, ws = [], []
    for w in range(len(bounds) - 1):
        for i in range(bounds[w], bounds[w + 1]):
            cw.append(w)
            ws.append(bounds[w])
    return np.array(cw, np.int64), np.array(ws, np.int64)


def plan(dur, cw, speed, cumulative):
    d = (dur / np.float32(speed)).astype(np.float32)
    n = int(cw[-1]) + 1
    sums = np.zeros(n, np.float64)
    for i, w in enumerate(cw):
        sums[w] += float(d[i])
    if cumulative:
        ends = np.round(np.cumsum(sums)).astype(np.int64)
        counts = np.diff(ends, prepend=0).clip(min=0)
    else:
        counts = np.clip(np.round(sums), 1, 250).astype(np.int64)
    fw, fp = [], []
    for w in range(n):
        for k in range(counts[w]):
            if len(fw) < 3000:
                fw.append(w)
                fp.append(k / counts[w])
    return d, np.array(fw, np.int64), np.array(fp, np.float32)


def run(kind, folder, ids, seed):
    s = {p.stem: ort.InferenceSession(str(p), providers=["CPUExecutionProvider"]) for p in folder.glob("*.onnx")}
    ids = np.array(ids, np.int64)
    cw, ws = words(len(ids), ids)
    feeds = {"ids": ids[None]}
    if kind == "ahenk":
        feeds["style"] = np.array([0], np.int64)
    h, dur = s["text"].run(["h", "dur"], feeds)
    d, fw, fp = plan(dur[0], cw, 1.0, kind == "okur")
    t = len(fw)
    tl = {"h": h, "dur": d[None], "cw": cw[None], "wstart": ws[None], "fw": fw[None], "fp": fp[None]}
    noise = Noise(seed)
    if kind == "ema":
        lat = s["sound"].run(None, {**tl, "noise": noise.fill(4 * t * LATENT).reshape(1, 4, t, LATENT)})[0]
        return s["decoder"].run(None, {"latents": lat})[0].reshape(-1)
    if kind == "okur":
        z = s["sample"].run(None, {**tl, "noise": noise.fill(4 * t * LATENT).reshape(4, 1, t, LATENT)})[0]
        return s["decoder"].run(None, {"z": z})[0].reshape(-1)
    cond = s["cond"].run(None, tl)[0]
    x = noise.fill(t * LATENT).reshape(1, t, LATENT)
    for k in range(16):
        x = s["step"].run(None, {"x": x, "cond": cond, "t": np.array([k / 16], np.float32),
                                 "dt": np.array([1 / 16], np.float32), "cfg": np.array([2.0], np.float32)})[0]
    lat = x[0]
    parts = []
    for st in range(0, t, 100):
        e = min(t, st + 100)
        a, b = max(0, st - 8), min(t, e + 8)
        z = np.ascontiguousarray(lat[a:b].T[None])
        audio = s["decoder"].run(None, {"z": z})[0].reshape(-1)
        parts.append(audio[(st - a) * HOP:(e - a) * HOP])
    return np.concatenate(parts)


def main():
    models, out = Path(sys.argv[1]), Path(sys.argv[2])
    bad = 0
    for kind, name in [("ema", "ema-lightning"), ("okur", "okur-tts"), ("ahenk", "ahenk-cep")]:
        ids_file = out / f"{name}_parity.txt"
        if not ids_file.exists():
            print(f"{name}: Dart çıktısı yok")
            bad = 1
            continue
        ids = [int(x) for x in ids_file.read_text().strip().split(",")]
        dart = np.fromfile(out / f"{name}_parity.f32", dtype=np.float32)
        ref = run(kind, models / name, ids, (7 * 1000003) & 0xFFFFFFFF)
        n = min(len(dart), len(ref))
        diff = float(np.max(np.abs(dart[:n] - ref[:n]))) if n else 1.0
        corr = float(np.corrcoef(dart[:n], ref[:n])[0, 1]) if n > 1 else 0.0
        ok = len(dart) == len(ref) and corr > 0.999
        print(f"{name}: Dart {len(dart)} örnek, Python {len(ref)} örnek, en büyük fark {diff:.5f}, benzerlik {corr:.6f}"
              f" -> {'AYNI' if ok else 'FARKLI'}")
        bad |= not ok
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
