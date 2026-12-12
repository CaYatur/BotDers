import json, os, sys, shutil, subprocess, time, re
import numpy as np, soundfile as sf, onnx, sherpa_onnx

OUT = 'out'; os.makedirs(OUT, exist_ok=True)
SENTS = [
    "Merhaba arkadaşlar! Ben İzcan. Bugün nasılsınız?",
    "Haydi arkadaşlar, ders zamanı! Sınıflarımıza gidelim.",
    "Bir bilmece soruyorum: Dört ayağı var ama yürüyemez. Bu nedir?",
    "Aferin sana! Doğru cevap verdin, çok güzel.",
    "Seni tam duyamadım, bir daha söyler misin?",
    "Dokuz artı yedi kaç eder?",
]

def piper_to_sherpa(name, onnx_path, json_path, espeak_dir):
    d = f'models/{name}'; os.makedirs(d, exist_ok=True)
    cfg = json.load(open(json_path))
    m = onnx.load(onnx_path)
    meta = {"model_type": "vits", "comment": "piper", "language": "Turkish",
            "voice": cfg.get("espeak", {}).get("voice", "tr"), "has_espeak": "1",
            "n_speakers": str(cfg.get("num_speakers", 1)),
            "sample_rate": str(cfg["audio"]["sample_rate"]), "version": "1", "has_g2pw": "0"}
    del m.metadata_props[:]
    for k, v in meta.items():
        p = m.metadata_props.add(); p.key = k; p.value = v
    onnx.save(m, f'{d}/{name}.onnx')
    shutil.copy(json_path, f'{d}/{name}.onnx.json')
    with open(f'{d}/tokens.txt', 'w') as f:
        for s, ids in cfg["phoneme_id_map"].items():
            f.write(f"{s} {ids[0]}\n")
    shutil.copytree(espeak_dir, f'{d}/espeak-ng-data')
    print(name, cfg.get("audio"), cfg.get("inference"), cfg.get("espeak"), flush=True)
    return d

def tts(d, name):
    return sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(
        model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                model=f'{d}/{name}.onnx', tokens=f'{d}/tokens.txt', data_dir=f'{d}/espeak-ng-data'),
            num_threads=2), max_num_sentences=1))

voices = {}
base = 'k2'
for v in ['dfki', 'fettah', 'fahrettin']:
    voices[v] = (f'{base}/vits-piper-tr_TR-{v}-medium', f'tr_TR-{v}-medium')
esp = f'{base}/vits-piper-tr_TR-dfki-medium/espeak-ng-data'
voices['ilkiz'] = (piper_to_sherpa('ilkiz', 'hf/ilkiz.onnx', 'hf/ilkiz.onnx.json', esp), 'ilkiz')
voices['eren'] = (piper_to_sherpa('eren', 'hf/model.onnx', 'hf/config.json', esp), 'eren')

results = {}
for v, (d, n) in voices.items():
    t = tts(d, n)
    for speed, tag in [(1.0, 'normal'), (0.85, 'yavas')]:
        for i, s in enumerate(SENTS):
            a = t.generate(s, sid=0, speed=speed)
            fn = f'{OUT}/{v}_{tag}_{i+1}.wav'
            sf.write(fn, np.array(a.samples, dtype=np.float32), a.sample_rate)
            results.setdefault(v + '_' + tag, []).append(fn)
    # tek dosyada hepsi
print('piper done', flush=True)

# EMA Lightning ve Ahenk Cep (PyTorch, karşılaştırma için)
def try_ema():
    try:
        from ema_lightning import EMA  # type: ignore
    except Exception as e:
        print('ema import', e, flush=True); return
    try:
        m = EMA.load() if hasattr(EMA, 'load') else EMA()
        for i, s in enumerate(SENTS):
            r = m.say(s)
            sf.write(f'{OUT}/ema_normal_{i+1}.wav', r.audio, r.sample_rate)
            results.setdefault('ema_normal', []).append(f'{OUT}/ema_normal_{i+1}.wav')
    except Exception as e:
        print('ema run', repr(e), flush=True)
try_ema()

def try_ahenk():
    try:
        from huggingface_hub import snapshot_download
        d = snapshot_download("ozgurguler/ahenk-cep-tr", allow_patterns=["*.pt", "ahenk_cep.py", "config.json"])
        sys.path.insert(0, d)
        from ahenk_cep import AhenkCep
        t = AhenkCep(f"{d}/student.pt", f"{d}/decoder.pt")
        for i, s in enumerate(SENTS):
            audio, sr = t.say(s)
            fn = f'{OUT}/ahenk_normal_{i+1}.wav'
            sf.write(fn, audio, sr)
            results.setdefault('ahenk_normal', []).append(fn)
    except Exception as e:
        print('ahenk', repr(e), flush=True)
try_ahenk()

# Anlaşılırlık: faster-whisper medium ile
from faster_whisper import WhisperModel
wm = WhisperModel('medium', device='cpu', compute_type='int8')
def norm(s):
    s = s.replace('İ', 'i').replace('I', 'ı').lower()
    return re.sub(r"[^a-zçğıöşü0-9 ]", " ", s).split()
def wer(r, h):
    r, h = norm(r), norm(h)
    d = [[0]*(len(h)+1) for _ in range(len(r)+1)]
    for i in range(len(r)+1): d[i][0] = i
    for j in range(len(h)+1): d[0][j] = j
    for i in range(1, len(r)+1):
        for j in range(1, len(h)+1):
            d[i][j] = min(d[i-1][j]+1, d[i][j-1]+1, d[i-1][j-1]+(r[i-1] != h[j-1]))
    return d[-1][-1], len(r)
rep = []
for k, files in results.items():
    e = n = 0; durs = 0
    for i, fn in enumerate(files):
        segs, _ = wm.transcribe(fn, language='tr', beam_size=5)
        hyp = ' '.join(s.text for s in segs)
        a, b = wer(SENTS[i], hyp); e += a; n += b
        durs += sf.info(fn).duration
        rep.append(f'{k}\t{i+1}\t{a}/{b}\t{hyp.strip()}')
    rep.append(f'== {k}: WER {100*e/n:.1f}%  toplam süre {durs:.1f} sn')
    print(rep[-1], flush=True)
open(f'{OUT}/sonuclar.txt', 'w').write('\n'.join(rep))
# Dinlemek için her ses için tek dosya: cümleler arka arkaya
for k, files in results.items():
    parts = []; sr0 = None
    for fn in files:
        a, sr = sf.read(fn, dtype='float32')
        if sr0 is None: sr0 = sr
        if sr != sr0: continue
        parts += [a, np.zeros(int(0.6 * sr0), dtype=np.float32)]
    sf.write(f'{OUT}/ORNEK_{k}.wav', np.concatenate(parts), sr0)
for v in ['ilkiz', 'eren']:
    subprocess.run(['tar', 'cjf', f'{OUT}/vits-piper-tr_TR-{v}-medium.tar.bz2', '-C', 'models', v], check=True)
