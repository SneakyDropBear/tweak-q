let remotePage = #"""
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>Tweak Q</title>
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="apple-mobile-web-app-title" content="Tweak Q">
<meta name="theme-color" content="#0d0f16">
<link rel="apple-touch-icon" href="/icon.png">
<link rel="manifest" href="/manifest.webmanifest">
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html{height:100%;background:#0d0f16}
body{margin:0;min-height:100%;color-scheme:dark;color:#fff;font:16px/1.35 -apple-system,system-ui,sans-serif;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none;touch-action:manipulation;overscroll-behavior:none}
body::before{content:"";position:fixed;inset:-10%;z-index:-1;background:radial-gradient(60% 45% at 15% 12%,#3f6fb5,#0000),radial-gradient(60% 45% at 95% 35%,#8a4a86,#0000),radial-gradient(75% 45% at 25% 95%,#1f7f83,#0000),#171a2b}
main,#pair{display:flex;flex-direction:column;justify-content:center;gap:12px;max-width:440px;min-height:100vh;min-height:100dvh;margin:auto;padding:calc(env(safe-area-inset-top) + 12px) calc(env(safe-area-inset-right) + 12px) calc(env(safe-area-inset-bottom) + 12px) calc(env(safe-area-inset-left) + 12px)}
.glass{border-radius:26px;padding:14px;background:#0a0a0c73;-webkit-backdrop-filter:blur(28px) saturate(1.6);backdrop-filter:blur(28px) saturate(1.6);box-shadow:inset 0 0 0 .5px #ffffff38,inset 0 1px 1px #ffffff2e,0 12px 36px #0006;text-shadow:0 1px 2px #0009}
header{display:flex;align-items:center;gap:8px}
h1{font-size:17px;font-weight:600;margin:0 auto 0 2px;white-space:nowrap}
button,input[type=text]{font:inherit;color:inherit;background:#ffffff1c;border:0;box-shadow:inset 0 0 0 .5px #ffffff30;border-radius:22px;min-height:44px;padding:0 16px}
button:active{background:#ffffff38}
button:focus-visible,select:focus-visible,input:focus-visible,.track:focus-visible{outline:2px solid #fff;outline-offset:2px}
.icon{display:grid;place-items:center;width:46px;padding:0;flex:none;color:#ffffffb3}
.icon svg{width:20px;height:20px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
#power svg{stroke-width:2.6}#power[aria-pressed=true]{color:#32d74b}
#more[aria-expanded=true]{color:#fff;background:#ffffff38}
#mute[aria-pressed=true]{color:#ff6961}#mute .waves,#mute[aria-pressed=true] .cross{display:inline}#mute .cross,#mute[aria-pressed=true] .waves{display:none}
.preset{position:relative;min-width:0;flex:0 1 auto}
.preset::after{content:"";position:absolute;right:10px;top:50%;width:6px;height:6px;margin-top:-6px;border:solid #ffffffb3;border-width:0 2px 2px 0;transform:rotate(45deg);pointer-events:none}
select{-webkit-appearance:none;appearance:none;font:inherit;color:#ffffffe0;background:none;border:0;border-radius:12px;width:100%;min-height:44px;padding:0 26px 0 8px;text-align:right;text-align-last:right;text-overflow:ellipsis;text-shadow:inherit}
option{color:#fff;background:#222}
#bands{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));margin-top:6px}
.band{text-align:center;font-size:12px;font-variant-numeric:tabular-nums;padding:6px 0;border-radius:10px}
.band small{font-size:12px;color:#ffffffa6}
.full .band.on{background:#ffffff1f}
.track{position:relative;height:clamp(110px,38vh,300px);margin:6px 0;touch-action:none;--knob:22px}
.track i{position:absolute;left:50%;width:4px;margin-left:-2px;border-radius:2px}
.track .rail{top:0;bottom:0;background:#ffffff2b}
.track b{position:absolute;left:50%;width:var(--knob);height:var(--knob);margin:calc(var(--knob)/-2) 0 0 calc(var(--knob)/-2);border-radius:50%;background:#fff;box-shadow:0 1px 3px #0009}
.row{display:grid;grid-template-columns:82px minmax(0,1fr) 72px;align-items:center;min-height:46px;gap:10px;font-size:15px}
.row output{text-align:right;font-variant-numeric:tabular-nums;color:#ffffffc4}
.vol{grid-template-columns:46px minmax(0,1fr) 42px}
input[type=range]{-webkit-appearance:none;appearance:none;background:none;width:100%;height:44px;margin:0;--a:0%;--b:0%}
input[type=range]::-webkit-slider-runnable-track{height:4px;border-radius:2px;background:linear-gradient(90deg,#ffffff2b var(--a),#fffc var(--a) var(--b),#ffffff2b var(--b))}
input[type=range]::-moz-range-track{height:4px;border-radius:2px;background:linear-gradient(90deg,#ffffff2b var(--a),#fffc var(--a) var(--b),#ffffff2b var(--b))}
input[type=range]::-webkit-slider-thumb{-webkit-appearance:none;width:22px;height:22px;margin-top:-9px;border-radius:50%;background:#fff;box-shadow:0 1px 3px #0009}
input[type=range]::-moz-range-thumb{width:22px;height:22px;border:0;border-radius:50%;background:#fff;box-shadow:0 1px 3px #0009}
label.check{display:flex;align-items:center;justify-content:space-between;min-height:46px;font-size:15px}
label.check input{width:22px;height:22px;margin:0;accent-color:#32d74b}
#status{font-size:13px;color:#ffffffc4;padding:0 2px 2px}
#noVolume{color:#ffffffc4;font-size:14px;margin:4px 2px 2px}
.off #bands,.off #details{opacity:.45}
#pair p{margin:10px 2px 14px}#pair form{display:flex;gap:10px}#pair input{flex:1;min-width:0;text-transform:uppercase;letter-spacing:.1em}
@media(orientation:landscape) and (max-height:500px){main{max-width:720px}.track{height:clamp(90px,36vh,160px)}}
[hidden]{display:none!important}
</style></head><body>
<div id="pair" hidden><div class="glass"><h1>Tweak Q</h1><p id="pairText">Enter the pairing code shown in Tweak Q on your Mac, under Phone remote.</p>
<form><input type="text" id="code" aria-label="Pairing code" autocomplete="off" autocapitalize="characters" maxlength="9" placeholder="ABCD-EFGH"><button>Pair</button></form></div></div>
<main id="app" hidden>
<section class="glass" aria-label="EQ">
<header><h1>Tweak Q</h1><div class="preset"><select id="preset" aria-label="Preset"></select></div>
<button id="more" class="icon" aria-label="Full EQ" aria-expanded="false" aria-controls="details"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 6h9m4 0h5M3 12h3m4 0h11M3 18h11m4 0h3"/><circle cx="14" cy="6" r="2"/><circle cx="8" cy="12" r="2"/><circle cx="16" cy="18" r="2"/></svg></button>
<button id="power" class="icon" aria-label="EQ" aria-pressed="false"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3v9M6.3 6.8a8 8 0 1 0 11.4 0"/></svg></button></header>
<div id="bands"></div>
</section>
<section class="glass" aria-label="Volume">
<div id="status" role="status"></div>
<div class="row vol"><button id="mute" class="icon" aria-label="Mute" aria-pressed="false"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9.5v5h3.5L12 19V5L7.5 9.5z"/><path class="waves" d="M15.5 9a4.2 4.2 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"/><path class="cross" d="M16 9.5l5 5m0-5l-5 5"/></svg></button><input type="range" id="volume" aria-label="Volume" min="0" max="1" step="0.01"><output id="volumeOut"></output></div>
<p id="noVolume" hidden>This output’s volume can’t be set from the Mac. Open the full EQ and use Level instead.</p>
</section>
<section class="glass" id="details" aria-label="Full EQ" hidden>
<div class="row"><label for="freq">Frequency</label><input type="range" id="freq" min="0" max="1" step="0.001"><output id="freqOut"></output></div>
<div class="row"><label for="q">Width (Q)</label><input type="range" id="q" min="-1.204" max="2.3026" step="0.01"><output id="qOut"></output></div>
<div class="row"><label for="level">Level</label><input type="range" id="level" min="-12" max="12" step="0.1"><output id="levelOut"></output></div>
<div class="row"><label for="pan">Pan</label><input type="range" id="pan" min="-1" max="1" step="0.01"><output id="panOut"></output></div>
<label class="check">Prevent clipping<input type="checkbox" id="clip"></label>
</section>
</main>
<script>{
const $=id=>document.getElementById(id),colors=['#ff453a','#ff9f0a','#ffd60a','#32d74b','#66d4cf','#64d2ff','#0a84ff','#bf5af2'];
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
  const move=e=>{const r=t.getBoundingClientRect();let g=clamp((r.height/2-(e.clientY-r.top))/(r.height-22)*24,-12,12);if(Math.abs(g)<.4)g=0;setBand(i,{gain:g})};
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
  $('power').setAttribute('aria-pressed',state.enabled);
  $('status').textContent=!state.enabled?'EQ is off. Audio is untouched.':state.output?state.output:'Starting…';
  const v=state.volume!=null;document.querySelector('.vol').hidden=!v;$('noVolume').hidden=v;$('volume').value=state.volume??0;
  $('volumeOut').textContent=Math.round((state.volume??0)*100)+'%';$('mute').style.visibility=state.muted==null?'hidden':'';$('mute').setAttribute('aria-pressed',!!state.muted);
  const names=state.presets.includes(state.preset)?state.presets:['Custom',...state.presets];
  if($('preset').dataset.names!==names.join('\n')){$('preset').dataset.names=names.join('\n');$('preset').replaceChildren(...names.map(n=>new Option(n,n)))}
  $('preset').value=state.preset;
  state.bands.forEach((b,i)=>{
    const d=$('bands').children[i],y=`50% - (100% - 22px)*${b.gain/24}`,h=`(100% - 22px)*${Math.abs(b.gain)/24}`,t=d.querySelector('.track'),f=d.querySelector('.fill');
    d.classList.toggle('on',i===selected);d.querySelector('span').textContent=sign(b.gain);d.querySelector('small').textContent=hz(b.frequency);
    d.querySelector('b').style.top=`calc(${y})`;f.style.top=b.gain>0?`calc(${y})`:'50%';f.style.height=`calc(${h})`;
    t.setAttribute('aria-label',hz(b.frequency)+' hertz');t.setAttribute('aria-valuenow',b.gain.toFixed(1));
  });
  const b=state.bands[selected];
  $('freq').value=Math.log(b.frequency/300)/Math.log(20000/300);$('freqOut').textContent=hz(b.frequency)+' Hz';
  $('q').value=Math.log(b.q);$('qOut').textContent=b.q.toFixed(2);
  $('level').value=state.preamp;drawLevel();
  const p=Math.round(state.pan*100);$('pan').value=state.pan;$('panOut').textContent=p?Math.abs(p)+'% '+(p<0?'L':'R'):'Centre';
  $('clip').checked=state.preventClipping;
  for(const r of document.querySelectorAll('input[type=range]')){
    const at=(r.value-r.min)/(r.max-r.min),from=r.id==='level'||r.id==='pan'?.5:0,x=v=>`calc(11px + (100% - 22px)*${v})`;
    r.style.setProperty('--a',from?x(Math.min(from,at)):'0%');r.style.setProperty('--b',x(Math.max(from,at)));
  }
}
function showDetails(on){$('details').hidden=!on;$('app').classList.toggle('full',on);$('more').setAttribute('aria-expanded',on);try{localStorage.full=on?1:''}catch{}}
for(const id of['volume','freq','q','level','pan']){$(id).addEventListener('pointerdown',()=>touching++);for(const e of['pointerup','pointercancel'])$(id).addEventListener(e,()=>touching=Math.max(0,touching-1))}
$('freq').oninput=e=>setBand(selected,{frequency:300*(20000/300)**e.target.value});
$('q').oninput=e=>setBand(selected,{q:Math.exp(e.target.value)});
$('level').oninput=e=>{state.preamp=+e.target.value;change({preamp:state.preamp});draw()};
$('pan').oninput=e=>{state.pan=Math.abs(e.target.value)<.04?0:+e.target.value;change({pan:state.pan});draw()};
$('volume').oninput=e=>{state.volume=+e.target.value;if(state.volume&&state.muted)state.muted=false;change({volume:state.volume});draw()};
$('mute').onclick=()=>{state.muted=!state.muted;change({muted:state.muted});draw()};
$('more').onclick=()=>showDetails($('details').hidden);
$('clip').onchange=e=>{state.preventClipping=e.target.checked;change({preventClipping:state.preventClipping})};
$('power').onclick=()=>{state.enabled=!state.enabled;state.output='';change({enabled:state.enabled});draw()};
$('preset').onchange=e=>{if(e.target.value!=='Custom')change({preset:e.target.value})};
document.querySelector('#pair form').onsubmit=e=>{e.preventDefault();code=clean($('code').value);location.hash=code;poll()};
document.addEventListener('visibilitychange',()=>{touching=0;poll()});
try{showDetails(!!localStorage.full)}catch{}
code?poll():showPair();
setInterval(poll,1000);
}</script></body></html>
"""#

// No start_url, so a Home Screen app keeps the paired address it was added from.
let remoteManifest = #"""
{"name":"Tweak Q","short_name":"Tweak Q","display":"standalone","background_color":"#0d0f16","theme_color":"#0d0f16",
"icons":[{"src":"/icon.png","sizes":"180x180","type":"image/png"},{"src":"/icon-512.png","sizes":"512x512","type":"image/png","purpose":"any maskable"}]}
"""#
