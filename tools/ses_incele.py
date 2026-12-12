import os, subprocess, glob, json
from huggingface_hub import HfApi, hf_hub_download, snapshot_download
api = HfApi()
REPOS = [('oddadmix/tiny-voca-turkish','model'), ('ahakan/okur-tts','model'), ('Vyvo/drifting-tts-tr','model'),
         ('canberkkkkkk/ema-lightning','model'), ('ozgurguler/ahenk-cep-tr','model'),
         ('mrfakename/ema-lightning-webgpu','space')]
def sh(c): print(subprocess.run(c, shell=True, capture_output=True, text=True).stdout[-20000:])
def show(path, n=400):
    try:
        lines = open(path, errors='replace').read().splitlines()
        print(f'===== FILE {path} ({len(lines)} satır)'); print('\n'.join(lines[:n]))
    except Exception as e: print('okunamadı', path, e)
def onnx_io(p):
    import onnx
    try:
        m = onnx.load(p, load_external_data=False)
        print(f'##### ONNX {p} {os.path.getsize(p)} B opset={[o.version for o in m.opset_import]}')
        for i in m.graph.input: print('  IN ', i.name, i.type.tensor_type.elem_type, [d.dim_value or d.dim_param for d in i.type.tensor_type.shape.dim])
        for o in m.graph.output: print('  OUT', o.name, o.type.tensor_type.elem_type, [d.dim_value or d.dim_param for d in o.type.tensor_type.shape.dim])
        print('  META', {p.key: p.value[:200] for p in m.metadata_props})
        ops = sorted({n.op_type for n in m.graph.node}); print('  OPS', ops)
    except Exception as e: print('onnx hata', p, e)
for rid, typ in REPOS:
    print(f'\n\n################ {rid} ({typ})')
    try:
        files = [(f.path, getattr(f, 'size', None)) for f in api.list_repo_tree(rid, repo_type=typ, recursive=True)]
        for f in files: print('  ', f)
    except Exception as e:
        print('liste hata', e); continue
    d = f'/tmp/r/{rid.replace("/","_")}'
    small = [p for p, s in files if s and (s < 2_000_000 and p.endswith(('.py','.json','.js','.md','.txt','.toml','.html','.cfg','.yaml','.mjs','.ts')))]
    onx = [p for p, s in files if p.endswith('.onnx') and s and s < 400_000_000]
    try:
        snapshot_download(rid, repo_type=typ, local_dir=d, allow_patterns=small + onx)
    except Exception as e: print('indirme hata', e)
    for p in small:
        if p.endswith('.md') and 'README' not in p: continue
        show(f'{d}/{p}', 300 if p.endswith('.md') else 500)
    for p in onx: onnx_io(f'{d}/{p}')
print('\n\n################ okur github')
sh('git clone -q --depth 1 https://github.com/ahmethakanbesel/okur-tts /tmp/okurgh && find /tmp/okurgh -type f -not -path "*/.git/*" | head -100')
for f in glob.glob('/tmp/okurgh/**/*.py', recursive=True):
    if os.path.getsize(f) < 60000: show(f, 600)
print('\n\n################ ahenk github')
sh('git clone -q --depth 1 https://github.com/ozguradmin/ahenk-turkish-tts /tmp/ahenk && find /tmp/ahenk/site /tmp/ahenk/tts/small /tmp/ahenk/tools -type f | head -200')
for f in glob.glob('/tmp/ahenk/tts/small/**/*.py', recursive=True) + glob.glob('/tmp/ahenk/site/**/*.js', recursive=True) + glob.glob('/tmp/ahenk/site/**/*.html', recursive=True) + glob.glob('/tmp/ahenk/tools/**/*onnx*', recursive=True):
    if os.path.getsize(f) < 80000: show(f, 700)
sh('grep -rIl "onnx" /tmp/ahenk --include=*.py --include=*.js --include=*.html --include=*.yml | head -50')
print('\n\n################ ahenk pages')
sh('git clone -q --depth 1 --branch gh-pages https://github.com/ozguradmin/ahenk-turkish-tts /tmp/ahenkpages 2>&1; find /tmp/ahenkpages -type f -not -path "*/.git/*" -exec ls -la {} \; | head -80')
for f in glob.glob('/tmp/ahenkpages/**/*.js', recursive=True) + glob.glob('/tmp/ahenkpages/**/*.html', recursive=True):
    if os.path.getsize(f) < 120000: show(f, 900)
for f in glob.glob('/tmp/ahenkpages/**/*.onnx', recursive=True): onnx_io(f)
sh('curl -sL https://ozguradmin.github.io/ahenk-turkish-tts/ | head -c 20000')
