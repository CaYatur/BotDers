/// Uzaktan yönetim panelinin tek sayfalık arayüzü (tarayıcıda açılır).
const String remotePanelHtml = r'''<!doctype html>
<html lang="tr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Robot Yönetim</title>
<style>
  :root{--bg:#0b1638;--card:#13224f;--fg:#e8f1ff;--mut:#9fb3d9;--acc:#5ce1ff;--ok:#4cd98a;--bad:#ff6b6b}
  *{box-sizing:border-box} body{margin:0;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:var(--bg);color:var(--fg)}
  header{padding:14px 18px;display:flex;gap:12px;align-items:center;flex-wrap:wrap;border-bottom:1px solid #22356e}
  header h1{font-size:20px;margin:0} .pill{padding:4px 10px;border-radius:99px;background:#22356e;color:var(--mut);font-size:13px}
  main{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:14px;padding:14px}
  section{background:var(--card);border-radius:14px;padding:14px}
  h2{font-size:15px;margin:0 0 10px;color:var(--acc)}
  input,textarea,select{width:100%;padding:9px 10px;border-radius:9px;border:1px solid #2b4280;background:#0d1a42;color:var(--fg);font:inherit}
  textarea{min-height:90px;font-family:ui-monospace,Consolas,monospace;font-size:12px}
  button{padding:8px 12px;border-radius:9px;border:0;background:#2a6df4;color:#fff;font:inherit;cursor:pointer;margin:3px 3px 3px 0}
  button.sec{background:#2b3f78} button.bad{background:#a83a4a}
  .row{display:flex;gap:6px;margin:6px 0} .row>*{flex:1} .row>button{flex:0 0 auto}
  .list div{display:flex;justify-content:space-between;align-items:center;padding:5px 0;border-bottom:1px solid #1e3068;font-size:14px}
  .mut{color:var(--mut);font-size:13px} #msg{position:fixed;bottom:14px;right:14px;padding:10px 14px;border-radius:10px;background:#000c;display:none}
  .kv{font-size:14px;line-height:1.7} .kv b{color:var(--mut);font-weight:500}
</style>
</head>
<body>
<header><h1 id="name">Robot</h1><span class="pill" id="state">...</span><span class="pill" id="clock"></span></header>
<main>
  <section>
    <h2>Durum</h2>
    <div class="kv" id="status"></div>
    <div class="row"><button class="sec" onclick="post('/api/sleep',{sleep:true})">Uyut</button><button class="sec" onclick="post('/api/sleep',{sleep:false})">Uyandır</button></div>
  </section>
  <section>
    <h2>Konuştur</h2>
    <div class="row"><input id="say" placeholder="Robot bunu söylesin..."><button onclick="sayIt()">Söyle</button></div>
    <div class="row"><input id="ask" placeholder="Robota soru sor (cevabı kendisi bulur)..."><button class="sec" onclick="askIt()">Sor</button></div>
    <div class="mut">İfade göster:</div>
    <div id="emotions"></div>
  </section>
  <section>
    <h2>Müzik</h2>
    <div class="list" id="songs"></div>
    <button class="bad" onclick="post('/api/music/stop')">Müziği durdur</button>
    <div class="row"><input type="file" id="songfile" accept="audio/*"><button class="sec" onclick="uploadSong()">Yeni şarkı yükle</button></div>
  </section>
  <section>
    <h2>Duyurular</h2>
    <div class="list" id="anns"></div>
  </section>
  <section>
    <h2>Profil (yedek al / yükle)</h2>
    <p class="mut">Profil; botun adını, yüzünü, özelliklerini, duyurularını, şarkılarını ve soru-cevaplarını içerir.</p>
    <button onclick="location.href='/api/export.zip'">Profili indir (.zip)</button>
    <button class="sec" onclick="location.href='/api/export.zip?school=1'">Okul verisiyle indir</button>
    <div class="row"><input type="file" id="importfile" accept=".json,.zip"><button onclick="importProfile()">Yükle</button></div>
    <label class="mut"><input type="checkbox" id="keepSchool" style="width:auto" checked> Tabletteki okul verisini koru</label>
  </section>
  <section style="grid-column:1/-1">
    <h2>Gelişmiş: profili doğrudan düzenle (JSON)</h2>
    <textarea id="json" style="min-height:260px"></textarea>
    <button onclick="loadJson()" class="sec">Tabletten yükle</button><button onclick="saveJson()">Kaydet</button>
  </section>
</main>
<div id="msg"></div>
<script>
const $=id=>document.getElementById(id);
function toast(t,bad){const m=$('msg');m.textContent=t;m.style.display='block';m.style.color=bad?'#ff9b9b':'#bff5d4';clearTimeout(m._t);m._t=setTimeout(()=>m.style.display='none',3500)}
async function post(u,b){try{const r=await fetch(u,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(b||{})});const j=await r.json();toast(j.ok?'Tamam':(j.error||'Hata'),!j.ok);refresh();return j}catch(e){toast('Bağlantı hatası',true)}}
function esc(s){return String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]))}
const stateTr={idle:'Hazır',listening:'Dinliyor',thinking:'Düşünüyor',speaking:'Konuşuyor'};
let built=false;
async function refresh(){
  try{
    const s=await (await fetch('/api/status')).json();
    $('name').textContent=s.botName;
    $('state').textContent=s.sleeping?'Uykuda':(s.music?('♪ '+s.music):(stateTr[s.voice]||s.voice));
    $('clock').textContent=new Date(s.time).toLocaleTimeString('tr-TR',{hour:'2-digit',minute:'2-digit'});
    $('status').innerHTML='<b>Son duyduğu:</b> '+esc(s.lastHeard||'-')+'<br><b>Eşleşme:</b> '+esc(s.lastMatch||'-')+'<br><b>Son cevabı:</b> '+esc(s.lastBotMessage||'-')+'<br><b>Sıradaki duyuru:</b> '+esc(s.next||'yok');
    $('songs').innerHTML=s.songs.map(x=>'<div><span>'+esc(x.name)+(x.ready?'':' <span class=mut>(dosya yok)</span>')+'</span><span><button '+(x.ready?'':'disabled')+' onclick="post(\'/api/music/play\',{songId:\''+x.id+'\'})">Çal</button><button class="sec" onclick="uploadSong(\''+x.id+'\')">Dosya</button></span></div>').join('')||'<span class=mut>Şarkı yok</span>';
    $('anns').innerHTML=s.announcements.map(a=>'<div><span>'+esc(a.time)+' · '+esc(a.label)+' <span class=mut>'+esc(a.days)+(a.enabled?'':' · kapalı')+'</span></span><button class="sec" onclick="post(\'/api/announce/'+a.id+'\')">Şimdi çal</button></div>').join('')||'<span class=mut>Duyuru yok</span>';
    if(!built){built=true;$('emotions').innerHTML=s.emotions.map(e=>'<button class="sec" onclick="post(\'/api/emotion\',{emotion:\''+e+'\'})">'+e+'</button>').join('')}
  }catch(e){$('state').textContent='Bağlantı yok'}
}
function sayIt(){const t=$('say').value.trim();if(t){post('/api/say',{text:t});$('say').value=''}}
function askIt(){const t=$('ask').value.trim();if(t){post('/api/ask',{text:t});$('ask').value=''}}
async function sendFile(u,f){const r=await fetch(u,{method:'POST',headers:{'X-File-Name':encodeURIComponent(f.name)},body:f});return r.json()}
async function uploadSong(id){
  const f=$('songfile').files[0]; if(!f){toast('Önce bir ses dosyası seçin',true);return}
  const j=await sendFile('/api/song'+(id?('?id='+id):''),f); toast(j.ok?'Şarkı yüklendi':(j.error||'Hata'),!j.ok); refresh();
}
async function importProfile(){
  const f=$('importfile').files[0]; if(!f){toast('Dosya seçin',true);return}
  if(!confirm('Tabletteki profil bu dosyayla değiştirilecek. Devam edilsin mi?'))return;
  const j=await sendFile('/api/import?keepSchool='+($('keepSchool').checked?1:0),f); toast(j.message||(j.ok?'Yüklendi':'Hata'),!j.ok); refresh(); loadJson();
}
async function loadJson(){const j=await (await fetch('/api/profile')).json();$('json').value=JSON.stringify(j,null,2)}
async function saveJson(){
  let obj;try{obj=JSON.parse($('json').value)}catch(e){toast('JSON hatalı: '+e.message,true);return}
  const r=await fetch('/api/profile',{method:'PUT',headers:{'Content-Type':'application/json'},body:JSON.stringify(obj)});const j=await r.json();toast(j.ok?'Kaydedildi':(j.error||'Hata'),!j.ok);refresh();
}
$('say').addEventListener('keydown',e=>{if(e.key==='Enter')sayIt()});
$('ask').addEventListener('keydown',e=>{if(e.key==='Enter')askIt()});
refresh();loadJson();setInterval(refresh,3000);
</script>
</body>
</html>
''';
