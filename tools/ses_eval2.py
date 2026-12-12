# Yeni Türkçe ses adaylarını dener (geçici). Hatalar out/log.txt dosyasına yazılır.
import glob, importlib, importlib.util, inspect, json, os, re, shutil, subprocess, sys, traceback
import numpy as np, soundfile as sf

OUT = 'out'; os.makedirs(OUT, exist_ok=True)
LOG = open(f'{OUT}/r2_log.txt', 'w')
def log(*a):
    s = ' '.join(str(x) for x in a); print(s, flush=True); LOG.write(s + '\n'); LOG.flush()

SENTS = [
    "Merhaba arkadaşlar! Ben İzcan. Bugün nasılsınız?",
    "Haydi arkadaşlar, ders zamanı! Sınıflarımıza gidelim.",
    "Bir bilmece soruyorum: Dört ayağı var ama yürüyemez. Bu nedir?",
    "Aferin sana! Doğru cevap verdin, çok güzel.",
    "Seni tam duyamadım, bir daha söyler misin?",
    "Dokuz artı yedi kaç eder?",
]
results = {}
def save(key, i, audio, sr):
    fn = f'{OUT}/{key}_{i+1}.wav'
    sf.write(fn, np.asarray(audio, dtype=np.float32).reshape(-1), int(sr))
    results.setdefault(key, []).append(fn)

def run(name, f):
    try:
        log(f'--- {name}'); f(); log(f'+++ {name} tamam')
    except Exception:
        log(f'!!! {name} hata\n' + traceback.format_exc())

from huggingface_hub import snapshot_download
import sherpa_onnx, onnx

ESPEAK = 'k2/vits-piper-tr_TR-dfki-medium/espeak-ng-data'

def dfki():
    d = 'k2/vits-piper-tr_TR-dfki-medium'
    t = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
        vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=f'{d}/tr_TR-dfki-medium.onnx', tokens=f'{d}/tokens.txt', data_dir=ESPEAK), num_threads=2)))
    for i, s in enumerate(SENTS):
        a = t.generate(s, sid=0, speed=1.0); save('dfki', i, a.samples, a.sample_rate)
run('dfki', dfki)

# ---------------- Kokoro Türkçe ----------------
KD = snapshot_download('empiriolabsai/kokoro-turkish')
for p in sorted(glob.glob(f'{KD}/**', recursive=True)):
    if os.path.isfile(p): log('  ', os.path.relpath(p, KD), os.path.getsize(p))
shutil.copy(f'{KD}/g2p_tr.py', f'{OUT}/r2_kokoro_g2p_tr.py')
VOICES = sorted(glob.glob(f'{KD}/voices/*.bin'))
log('sesler', VOICES)

def kokoro_ref():
    import onnxruntime as ort
    sys.path.insert(0, KD)
    g2p = importlib.import_module('g2p_tr')
    log('g2p_tr üyeleri:', [n for n, v in inspect.getmembers(g2p) if callable(v) and not n.startswith('_')])
    cand = g2p.TurkishG2P()
    vocab = json.load(open(f'{KD}/config.json'))['vocab']
    sess = ort.InferenceSession(f'{KD}/onnx/model.onnx')
    ins = sess.get_inputs()
    log('girdiler:', [(x.name, x.shape, x.type) for x in ins])
    with open(f'{OUT}/r2_kokoro_fonem.txt', 'w') as ph_log:
        for s in SENTS:
            ph = cand(s)
            if isinstance(ph, (tuple, list)): ph = ph[0]
            raw = subprocess.run(['espeak-ng', '-v', 'tr', '-q', '--ipa=3', s], capture_output=True, text=True).stdout.strip()
            ph_log.write(f'{s}\n  g2p_tr: {ph}\n  espeak: {raw}\n')
    for vb in VOICES:
        v = os.path.basename(vb)[:-4]
        style = np.fromfile(vb, dtype=np.float32).reshape(-1, 256)
        for i, s in enumerate(SENTS):
            ph = cand(s)
            if isinstance(ph, (tuple, list)): ph = ph[0]
            ids = [vocab[c] for c in ph if c in vocab]
            inp = {ins[0].name: np.array([[0] + ids + [0]], dtype=np.int64),
                   ins[1].name: style[len(ids)].reshape(1, 256),
                   ins[2].name: np.array([1.0], dtype=np.float32)}
            save(f'kokoro_{v}', i, sess.run(None, inp)[0], 24000)
run('kokoro referans', kokoro_ref)

EXTRA = {'g': 'ɡ', 'ɫ': 'l', 'ʎ': 'l', 'ɦ': 'h'}
def kokoro_to_sherpa(src_onnx, tag, extra=False):
    d = f'models/kokoro-tr-{tag}'; os.makedirs(d, exist_ok=True)
    names = [os.path.basename(v)[:-4] for v in VOICES]
    m = onnx.load(src_onnx)
    meta = {'model_type': 'kokoro', 'language': 'Turkish', 'has_espeak': 1, 'sample_rate': 24000,
            'version': 1, 'voice': 'tr', 'style_dim': '510,1,256', 'n_speakers': len(VOICES),
            'speaker_names': ','.join(names), 'comment': 'kokoro-turkish (empiriolabsai), Apache-2.0'}
    del m.metadata_props[:]
    for k, v in meta.items():
        p = m.metadata_props.add(); p.key = k; p.value = str(v)
    onnx.save(m, f'{d}/model.onnx')
    with open(f'{d}/voices.bin', 'wb') as f:
        for v in VOICES: f.write(np.fromfile(v, dtype=np.float32).tobytes())
    vocab = json.load(open(f'{KD}/config.json'))['vocab']
    with open(f'{d}/tokens.txt', 'w') as f:
        for s, i in vocab.items(): f.write(f'{s} {i}\n')
        if extra:
            for a, b in EXTRA.items():
                if a not in vocab and b in vocab: f.write(f'{a} {vocab[b]}\n')
    shutil.copytree(ESPEAK, f'{d}/espeak-ng-data', dirs_exist_ok=True)
    return d, names

def kokoro_sherpa(tag, fn, extra=False):
    d, names = kokoro_to_sherpa(f'{KD}/onnx/{fn}', tag, extra)
    t = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
        kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(model=f'{d}/model.onnx', voices=f'{d}/voices.bin',
            tokens=f'{d}/tokens.txt', data_dir=f'{d}/espeak-ng-data'), num_threads=2)))
    for sid, n in enumerate(names):
        for i, s in enumerate(SENTS):
            a = t.generate(s, sid=sid, speed=1.0); save(f'sherpa_kokoro_{tag}_{n}', i, a.samples, a.sample_rate)
    subprocess.run(['tar', 'cjf', f'{OUT}/r2_kokoro-tr-{tag}.tar.bz2', '-C', 'models', f'kokoro-tr-{tag}'], check=True)
run('kokoro sherpa int8 eşlemeli', lambda: kokoro_sherpa('int8map', 'model_quantized.onnx', True))

# ---------------- Tiny-Voca Türkçe ----------------
def tinyvoca():
    d = snapshot_download('oddadmix/tiny-voca-turkish')
    sys.path.insert(0, f'{d}/code')
    from tiny_voca.infer import load_model, speak_text
    model = load_model(f'{d}/tiny-voca-turkish.pt')
    for voice in ['tr_male', 'tr_female']:
        for i, s in enumerate(SENTS):
            wave, _ = speak_text(model, s, voice)
            save(f'tinyvoca_{voice}', i, wave.detach().cpu().numpy(), 24000)
run('tiny-voca', tinyvoca)

# ---------------- Okur ----------------
def okur():
    d = snapshot_download('ahakan/okur-tts', local_dir='okur-tts')
    pass
    for i, s in enumerate(SENTS):
        fn = f'tmp_okur_{i}.wav'
        r = subprocess.run([os.environ.get('OKUR_BIN', 'okur'), 'say', s, '--model', 'okur-tts', '--out', fn], capture_output=True, text=True)
        if r.returncode: raise RuntimeError(r.stderr[-2000:])
        a, sr = sf.read(fn, dtype='float32'); save('okur', i, a, sr)
run('okur', okur)

# ---------------- Drifting TTS ----------------
def drifting():
    from drifting_tts.synthesize import Synthesizer
    tts = Synthesizer.from_pretrained("v3.2", "cpu")
    for spk in ['male', 'studio']:
        for i, s in enumerate(SENTS):
            wav, _ = tts(s, speaker=spk, cfg_scale=2.0, temperature=0.3, seed=0)
            save(f'drifting_{spk}', i, wav.detach().cpu().numpy() if hasattr(wav, 'cpu') else wav, 24000)
run('drifting', drifting)

# ---------------- Anlaşılırlık ----------------
def whisper():
    from faster_whisper import WhisperModel
    wm = WhisperModel('medium', device='cpu', compute_type='int8')
    def norm(s):
        s = s.replace('İ', 'i').replace('I', 'ı').lower()
        return re.sub(r"[^a-zçğıöşü0-9 ]", " ", s).split()
    def wer(r, h):
        r, h = norm(r), norm(h)
        dd = [[0]*(len(h)+1) for _ in range(len(r)+1)]
        for i in range(len(r)+1): dd[i][0] = i
        for j in range(len(h)+1): dd[0][j] = j
        for i in range(1, len(r)+1):
            for j in range(1, len(h)+1):
                dd[i][j] = min(dd[i-1][j]+1, dd[i][j-1]+1, dd[i-1][j-1]+(r[i-1] != h[j-1]))
        return dd[-1][-1], len(r)
    rep = []
    for k, files in results.items():
        e = n = 0; durs = 0
        for i, fn in enumerate(files):
            segs, _ = wm.transcribe(fn, language='tr', beam_size=5)
            hyp = ' '.join(x.text for x in segs)
            a, b = wer(SENTS[i], hyp); e += a; n += b
            durs += sf.info(fn).duration
            rep.append(f'{k}\t{i+1}\t{a}/{b}\t{hyp.strip()}')
        rep.append(f'== {k}: WER {100*e/n:.1f}%  toplam süre {durs:.1f} sn')
        log(rep[-1])
    open(f'{OUT}/r2_sonuclar.txt', 'w').write('\n'.join(rep))
run('whisper', whisper)

for k, files in results.items():
    parts = []; sr0 = None
    for fn in files:
        a, sr = sf.read(fn, dtype='float32')
        if sr0 is None: sr0 = sr
        if sr != sr0: continue
        parts += [a, np.zeros(int(0.6 * sr0), dtype=np.float32)]
    sf.write(f'{OUT}/r2_ORNEK_{k}.wav', np.concatenate(parts), sr0)
    for fn in files: os.remove(fn)
LOG.close()
