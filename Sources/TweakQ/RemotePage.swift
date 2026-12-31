let remotePage = #"""
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>Tweak Q</title>
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Tweak Q">
<meta name="theme-color" content="#121110">
<link rel="apple-touch-icon" href="/icon.png">
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
body{margin:0;color-scheme:dark;background:#121110;color:#f4f0e6;font:16px/1.4 -apple-system,system-ui,sans-serif;-webkit-user-select:none;user-select:none}
main,#pair{max-width:560px;margin:auto;padding:calc(env(safe-area-inset-top) + 16px) calc(env(safe-area-inset-right) + 16px) calc(env(safe-area-inset-bottom) + 20px) calc(env(safe-area-inset-left) + 16px)}
header{display:flex;align-items:center;gap:12px}
h1{font:700 28px/1.1 Didot,"Bodoni 72",serif;margin:0;flex:1}
button,select,input[type=text]{font:inherit;color:inherit;background:#2b2927;border:0;border-radius:12px;min-height:44px;padding:0 14px}
button:focus-visible,select:focus-visible,input:focus-visible,.track:focus-visible{outline:2px solid #6cb8ff;outline-offset:2px}
#power[aria-pressed=true]{background:#2f8f4e}
#status{color:#b9b2a6;margin:6px 0 14px;font-size:14px;min-height:20px}
select{width:100%}
#bands{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));margin:16px 0 8px}
.band{text-align:center;font-size:12px;font-variant-numeric:tabular-nums;padding:8px 0;border-radius:12px}
.band.on{background:#262422}
.track{position:relative;height:min(38vh,260px);margin:6px 0;touch-action:none}
.track i{position:absolute;left:50%;width:6px;margin-left:-3px;border-radius:3px}
.track .rail{top:0;bottom:0;background:#3a3734}
.track b{position:absolute;left:50%;width:30px;height:30px;margin:-15px 0 0 -15px;border-radius:50%;background:#fff;box-shadow:0 1px 5px #0008}
.row{display:grid;grid-template-columns:84px minmax(0,1fr) 76px;align-items:center;min-height:48px;gap:10px}
.row output{text-align:right;font-variant-numeric:tabular-nums}
input[type=range]{width:100%;height:44px;margin:0;accent-color:#6cb8ff}
hr{border:0;border-top:1px solid #3a3734;margin:10px 0}
label.check{display:flex;align-items:center;gap:10px;min-height:48px}
label.check input{width:22px;height:22px;accent-color:#6cb8ff}
.vol{margin-bottom:10px}#mute{padding:0}#mute[aria-pressed=true]{background:#b3372f}#noVolume{color:#b9b2a6;font-size:14px;margin:0 0 12px}
.off #bands,.off .row:not(.vol){opacity:.45}
#pair form{display:flex;gap:10px;margin-top:16px}#pair input{flex:1;min-width:0;text-transform:uppercase;letter-spacing:.1em}
[hidden]{display:none!important}
</style></head><body>
<div id="pair" hidden><h1>Tweak Q</h1><p id="pairText">Enter the pairing code shown in Tweak Q on your Mac, under Phone remote.</p>
<form><input type="text" id="code" aria-label="Pairing code" autocomplete="off" autocapitalize="characters" maxlength="9" placeholder="ABCD-EFGH"><button>Pair</button></form></div>
<main id="app" hidden>
<header><h1>Tweak Q</h1><button id="power" aria-pressed="false">Off</button></header>
<div id="status" role="status"></div>
<div class="row vol"><label for="volume">Volume</label><input type="range" id="volume" min="0" max="1" step="0.01"><button id="mute" aria-pressed="false">Mute</button></div>
<p id="noVolume" hidden>This output’s volume can’t be set from the Mac. Use Level below instead.</p>
<select id="preset" aria-label="Preset"></select>
<div id="bands"></div>
<div class="row"><label for="freq">Frequency</label><input type="range" id="freq" min="0" max="1" step="0.001"><output id="freqOut"></output></div>
<div class="row"><label for="q">Width (Q)</label><input type="range" id="q" min="-1.204" max="2.3026" step="0.01"><output id="qOut"></output></div>
<hr>
<div class="row"><label for="level">Level</label><input type="range" id="level" min="-12" max="12" step="0.1"><output id="levelOut"></output></div>
<div class="row"><label for="pan">Pan</label><input type="range" id="pan" min="-1" max="1" step="0.01"><output id="panOut"></output></div>
<label class="check"><input type="checkbox" id="clip">Prevent clipping</label>
</main>
<script>{
const $=id=>document.getElementById(id),colors=['#ff5b52','#ff9f3f','#ffd93b','#5fd068','#5fe0c4','#69d2ff','#4a96ff','#c653f0'];
const clamp=(v,a,b)=>Math.min(b,Math.max(a,v)),sign=v=>{const r=Math.round(v*10)/10;return(r<0?'-':'+')+Math.abs(r).toFixed(1)};
const hz=f=>f>=1e4?(f/1e3).toFixed(1)+'k':f>=1e3?(f/1e3).toFixed(2)+'k':String(Math.round(f));
const clean=s=>s.toUpperCase().replace(/[^A-Z0-9]/g,'');
let code=clean(decodeURIComponent(location.hash.slice(1))),state=null,selected=0,touching=0,queued=null,busy=false;
try{code=code||localStorage.code||''}catch{}

function showPair(message){$('app').hidden=true;$('pair').hidden=false;if(message)$('pairText').textContent=message}
async function call(path,body){
  const abort=new AbortController(),timer=setTimeout(()=>abort.abort(),4000);
  try{
    const r=await fetch(path,{method:body?'POST':'GET',headers:{'X-Tweak-Q':code},body:body&&JSON.stringify(body),signal:abort.signal});
    if(r.status===401){code='';try{delete localStorage.code}catch{}showPair('That code didn’t work. Enter the pairing code shown in Tweak Q on your Mac, under Phone remote.');return null}
    if(!r.ok)throw Error(r.status);
    return await r.json();
  }finally{clearTimeout(timer)}
}
function offline(){$('status').textContent='Can’t reach your Mac. Check that Tweak Q is open and both are on the same Wi-Fi.'}

// One request at a time; anything moved meanwhile is merged and sent next, so the last position always wins.
function change(c){
  queued={...queued,...c,...(c.bands?{bands:{...queued?.bands,...c.bands}}:{})};
  flush();
}
async function flush(){
  if(busy||!queued)return;
  busy=true;const body=queued;queued=null;
  try{const s=await call('/set',body);if(s&&!queued&&!touching){state=s;draw()}else if(s){state.headroom=s.headroom;drawLevel()}}catch{offline()}
  busy=false;flush();
}
async function poll(){
  if(code&&!document.hidden&&!busy&&!queued&&!touching){
    try{const s=await call('/state');if(s&&!busy&&!queued&&!touching){state=s;try{localStorage.code=code}catch{}$('pair').hidden=true;$('app').hidden=false;draw()}}catch{offline()}
  }
}
function setBand(i,c){Object.assign(state.bands[i],c);state.preset='Custom';change({bands:{[i]:state.bands[i]}});draw()}

colors.forEach((color,i)=>{
  const d=document.createElement('div');d.className='band';
  d.innerHTML='<span></span><div class="track" role="slider" tabindex="0" aria-orientation="vertical" aria-valuemin="-12" aria-valuemax="12"><i class="rail"></i><i class="fill"></i><b></b></div><small></small>';
  d.querySelector('.fill').style.background=color;
  const t=d.querySelector('.track');let last=0,moved=false;
  const move=e=>{const r=t.getBoundingClientRect();let g=clamp((.5-(e.clientY-r.top)/r.height)*24,-12,12);if(Math.abs(g)<.4)g=0;setBand(i,{gain:g})};
  let startY=0;
  t.onpointerdown=e=>{t.setPointerCapture(e.pointerId);touching++;moved=false;startY=e.clientY;selected=i;draw()};
  t.onpointermove=e=>{if(!t.hasPointerCapture(e.pointerId))return;if(moved||Math.abs(e.clientY-startY)>4){moved=true;move(e)}};
  t.onpointerup=t.onpointercancel=e=>{touching=Math.max(0,touching-1);if(!moved&&e.type==='pointerup'){if(e.timeStamp-last<350)setBand(i,{gain:0});last=e.timeStamp}};
  t.onkeydown=e=>{const s={ArrowUp:.5,ArrowDown:-.5}[e.key];if(s){e.preventDefault();selected=i;setBand(i,{gain:clamp(state.bands[i].gain+s,-12,12)})}};
  $('bands').append(d);
});
function drawLevel(){$('levelOut').textContent=sign(state.preamp+state.headroom)+' dB'}
function draw(){
  $('app').classList.toggle('off',!state.enabled);
  $('power').textContent=state.enabled?'On':'Off';$('power').setAttribute('aria-pressed',state.enabled);
  $('status').textContent=!state.enabled?'EQ is off. Audio is untouched.':state.output?'Playing through '+state.output:'Starting…';
  const v=state.volume!=null;document.querySelector('.vol').hidden=!v;$('noVolume').hidden=v;$('volume').value=state.volume??0;
  $('mute').hidden=state.muted==null;$('mute').textContent=state.muted?'Muted':'Mute';$('mute').setAttribute('aria-pressed',!!state.muted);
  const names=state.presets.includes(state.preset)?state.presets:['Custom',...state.presets];
  if($('preset').dataset.names!==names.join('\n')){$('preset').dataset.names=names.join('\n');$('preset').replaceChildren(...names.map(n=>new Option(n,n)))}
  $('preset').value=state.preset;
  state.bands.forEach((b,i)=>{
    const d=$('bands').children[i],y=50-b.gain/24*100,t=d.querySelector('.track'),f=d.querySelector('.fill');
    d.classList.toggle('on',i===selected);d.querySelector('span').textContent=sign(b.gain);d.querySelector('small').textContent=hz(b.frequency);
    d.querySelector('b').style.top=y+'%';f.style.top=Math.min(50,y)+'%';f.style.height=Math.abs(50-y)+'%';
    t.setAttribute('aria-label',hz(b.frequency)+' hertz');t.setAttribute('aria-valuenow',b.gain.toFixed(1));
  });
  const b=state.bands[selected];
  $('freq').value=Math.log(b.frequency/300)/Math.log(20000/300);$('freqOut').textContent=hz(b.frequency)+' Hz';
  $('q').value=Math.log(b.q);$('qOut').textContent=b.q.toFixed(2);
  $('level').value=state.preamp;drawLevel();
  const p=Math.round(state.pan*100);$('pan').value=state.pan;$('panOut').textContent=p?Math.abs(p)+'% '+(p<0?'L':'R'):'Centre';
  $('clip').checked=state.preventClipping;
}
for(const id of['volume','freq','q','level','pan']){$(id).addEventListener('pointerdown',()=>touching++);for(const e of['pointerup','pointercancel'])$(id).addEventListener(e,()=>touching=Math.max(0,touching-1))}
$('freq').oninput=e=>setBand(selected,{frequency:300*(20000/300)**e.target.value});
$('q').oninput=e=>setBand(selected,{q:Math.exp(e.target.value)});
$('level').oninput=e=>{state.preamp=+e.target.value;change({preamp:state.preamp});draw()};
$('pan').oninput=e=>{state.pan=Math.abs(e.target.value)<.04?0:+e.target.value;change({pan:state.pan});draw()};
$('volume').oninput=e=>{state.volume=+e.target.value;if(state.volume&&state.muted)state.muted=false;change({volume:state.volume});draw()};
$('mute').onclick=()=>{state.muted=!state.muted;change({muted:state.muted});draw()};
$('clip').onchange=e=>{state.preventClipping=e.target.checked;change({preventClipping:state.preventClipping})};
$('power').onclick=()=>{state.enabled=!state.enabled;state.output='';change({enabled:state.enabled});draw()};
$('preset').onchange=e=>{if(e.target.value!=='Custom')change({preset:e.target.value})};
document.querySelector('#pair form').onsubmit=e=>{e.preventDefault();code=clean($('code').value);location.hash=code;poll()};
document.addEventListener('visibilitychange',()=>{touching=0;poll()});
code?poll():showPair();
setInterval(poll,1000);
}</script></body></html>
"""#
