const style=`
#status {
 position:fixed;inset:0;visibility:visible;overflow:hidden;z-index:5;
 color:#fff1cd;background:#0b0c16;isolation:isolate;
 font-family:system-ui,-apple-system,sans-serif;
 transition:opacity .42s ease;
}
#status::before {
 content:"";position:absolute;inset:-8%;z-index:-2;
 background:url(faceoff.jpg) center/cover;filter:blur(24px) brightness(.32);
}
#poster {
 position:absolute;inset:0;
 background:url(faceoff.jpg) center 40%/cover no-repeat;z-index:-1;
}
#poster::after{
 content:"";position:absolute;inset:0;
 background:linear-gradient(transparent 69%,#08091370 88%,#080913b0);
}
#status.leaving{opacity:0;pointer-events:none}
#status.playable{display:none}
#status.playable #meter{display:none}
#meter{position:absolute;top:82%;width:min(44vw,76vh);left:50%;transform:translateX(-50%);z-index:2}
#meter header{display:flex;align-items:baseline;justify-content:space-between;font-size:clamp(11px,2.95vh,23px);font-weight:900;letter-spacing:.11em;text-transform:uppercase;text-shadow:0 2px 6px #000}
#percent{font-size:1.28em;letter-spacing:.01em;color:#ffda69;font-variant-numeric:tabular-nums;font-style:italic}
#track{position:relative;margin-top:1.2vh;transform:skewX(-13deg);padding:3px;border:1px solid #ffdb8599;background:#080912ed;border-radius:4px;box-shadow:0 4px 14px #0009}
#rail{height:clamp(6px,1.55vh,14px);background:#343142;overflow:hidden;border-radius:2px}
#fill{height:100%;width:0;position:relative;background:linear-gradient(90deg,#ff4514,#ff9f12 62%,#ffe482);box-shadow:0 0 12px #ff5e00;transition:width .18s linear}
#fill::after{content:"";position:absolute;inset:0;background:repeating-linear-gradient(90deg,transparent 0 18px,#5a10073d 18px 20px)}
#rail::after{content:"";position:absolute;inset:3px;background:linear-gradient(105deg,transparent 32%,#fff8 50%,transparent 68%) 150% 0/250% 100%;animation:shine 1.65s linear infinite}
@keyframes shine{to{background-position:-50% 0}}
#embers{position:absolute;inset:0;pointer-events:none}
#embers i{position:absolute;bottom:-4%;width:3px;height:5px;border-radius:100%;background:#ffda77;box-shadow:0 0 7px 2px #ff5317;animation:rise 4s infinite linear}
#embers i:nth-child(even){background:#b4edff;box-shadow:0 0 7px 2px #258cff}
@keyframes rise{0%{opacity:0}18%{opacity:.95}100%{opacity:0;transform:translate(4vw,-47vh) rotate(130deg) scale(.25)}}
#turn{display:none}
@media(orientation:portrait) and (pointer:fine){
 #status.playable{display:block;opacity:1;pointer-events:auto}
 #poster::after{background:linear-gradient(transparent 62%,#070917ab 78%,#07091755)}
 #meter{width:min(78vw,50vh);top:73%}
 #meter header{font-size:clamp(12px,1.8vh,22px)}
 #track{margin-top:.65vh}
 #rail{height:clamp(5px,.85vh,12px)}
 #turn{display:flex;flex-direction:column;align-items:center;gap:.55vh;position:absolute;bottom:max(5%,env(safe-area-inset-bottom));width:100%;text-align:center;font-size:clamp(13px,min(4vw,2.1vh),23px);font-weight:700;text-shadow:0 2px 6px #000}
 #turn svg{height:8.5vh;width:10vh;filter:drop-shadow(0 2px 4px #000)}
 #phone{transform-origin:32px 32px;animation:rotate-phone 2.8s ease-in-out infinite}
 #status.playable #turn{bottom:max(9%,env(safe-area-inset-bottom))}
}
@media(orientation:portrait) and (pointer:fine) and (min-aspect-ratio: 1/2){
 #poster{background-size:100% 100%}
}
@media(orientation:portrait) and (pointer:fine) and (min-aspect-ratio: 3/5){
 #poster{background-size:auto 100%;mask-image:linear-gradient(90deg,transparent,#000 19%,#000 81%,transparent)}
}
/* A turned mobile viewport keeps the canvas and splash in landscape coordinates. */
html,body{width:100%;height:100%;overflow:hidden;overscroll-behavior:none}
#canvas,#status{
 position:fixed!important;inset:auto;top:var(--game-y,0);left:var(--game-x,0);
 width:var(--game-w,100vw)!important;height:var(--game-h,100vh)!important;
 max-width:none;max-height:none;transform-origin:0 0;
}
html.grill-turned :is(#canvas,#status){transform:rotate(90deg) translateY(-100%)}
html.grill-turned #status.playable{display:none}
html.grill-turned #meter{width:min(44vh,76vw);top:82%}
html.grill-turned #meter header{font-size:clamp(11px,2.95vw,23px)}
html.grill-turned #track{margin-top:1.2vw}
html.grill-turned #rail{height:clamp(6px,1.55vw,14px)}
html.grill-turned #embers i{animation-name:rise-turned}
html.grill-turned #turn{display:none}
@keyframes rise-turned{0%{opacity:0}18%{opacity:.95}100%{opacity:0;transform:translate(4vh,-47vw) rotate(130deg) scale(.25)}}
@keyframes rotate-phone{0%,15%{transform:rotate(0)}55%,86%{transform:rotate(90deg)}100%{transform:rotate(0)}}
#status-notice{display:none;background:#171625ed;border:1px solid #ffbd52;border-radius:12px;padding:18px;max-width:80vw;overflow-wrap:anywhere;white-space:pre-line}
#status.failed #meter,#status.failed #turn{display:none}
@media(prefers-reduced-motion:reduce){#embers,#rail::after{display:none}#fill,#status{transition:none}#phone{animation:none;transform:rotate(45deg)}}
`;
const content=`
<div id="status">
 <div id="poster" role="img" aria-label="Grill Boxing"></div>
 <div id="embers" aria-hidden="true"></div>
 <div id="meter">
  <header><span id="phase">Загрузка</span><span id="percent">0%</span></header>
  <div id="track"><div id="rail" role="progressbar" aria-label="Загрузка игры" aria-valuemin="0" aria-valuemax="100"><div id="fill"></div></div></div>
 </div>
 <div id="turn">
  <svg viewBox="0 0 64 64" aria-hidden="true" fill="none" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">
   <g id="phone" stroke="#fff4d8"><rect x="20" y="11" width="24" height="42" rx="5" fill="#101426"/><path d="M29 48h6" stroke-width="2.5"/></g>
   <path d="M34 4A28 28 0 0 1 60 28m-7-5 7 6 3-9M30 60A28 28 0 0 1 4 36m7 5-7-6-3 9" stroke="#ffca40"/>
  </svg>
 <span id="turn-text">Поверните телефон горизонтально</span>
 </div>
 <div id="status-notice" role="alert"></div>
</div>
<script>
// Russian for browsers set to Russian or Ukrainian, English for everyone else (?lang=en|ru to check).
window.grillEN=(()=>{
 const asked=new URLSearchParams(location.search).get('lang');
 const code=(asked||navigator.language||'').toLowerCase();
 return !/^(ru|uk)\\b/.test(code);
})();
if(window.grillEN){
 document.documentElement.lang='en';
 document.getElementById('phase').textContent='Loading';
 document.getElementById('rail').setAttribute('aria-label','Loading the game');
 document.getElementById('turn-text').textContent='Turn your phone sideways';
}
// Shared with the engine patch in publish.cjs: canvas size and touch mapping follow this.
window.grillTurn=()=>window.grillViewport.turned;
// Some mobile browsers report the new orientation before the viewport has settled.
// Re-run Godot's canvas sizing once the physical rotation finishes.
let turnResizeTimer=0;
function syncTurn(){
 const root=document.documentElement,v=window.visualViewport;
 const app=navigator.standalone||matchMedia('(display-mode:standalone), (display-mode:fullscreen)').matches||document.fullscreenElement||document.webkitFullscreenElement;
 // Installed apps can draw under system overlays. A browser tab must fit its visible area.
 const rect=app?safeProbe.getBoundingClientRect():null;
 const w=app?Math.max(rect.width,innerWidth):v?.width||innerWidth;
 const h=app?Math.max(rect.height,innerHeight):v?.height||innerHeight;
 if(!w||!h)return;
 const turned=h>w&&(navigator.maxTouchPoints>0||matchMedia('(pointer:coarse)').matches);
 const frame={w:turned?h:w,h:turned?w:h,x:app?0:v?.offsetLeft||0,y:app?0:v?.offsetTop||0,turned};
 window.grillViewport=frame;
 root.classList.toggle('grill-turned',turned);
 for(const key of ['w','h','x','y'])root.style.setProperty('--game-'+key,frame[key]+'px');
}
window.addEventListener('resize',syncTurn,{passive:true});
window.visualViewport?.addEventListener('resize',syncTurn);
window.visualViewport?.addEventListener('scroll',syncTurn);
window.addEventListener('pageshow',syncTurn);
document.addEventListener('visibilitychange',settleTurn);
document.addEventListener('fullscreenchange',settleTurn);
document.addEventListener('webkitfullscreenchange',settleTurn);
matchMedia('(orientation:portrait)').addEventListener?.('change',syncTurn);
function settleTurn(){
 clearTimeout(turnResizeTimer);
 turnResizeTimer=setTimeout(()=>{
  syncTurn();
  window.dispatchEvent(new Event('resize'));
 },320);
}
window.addEventListener('orientationchange',settleTurn,{passive:true});
if(window.screen?.orientation?.addEventListener)window.screen.orientation.addEventListener('change',settleTurn,{passive:true});
const safeProbe=document.createElement('div');
safeProbe.style.cssText='position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
safeProbe.style.cssText+=';inset:0;box-sizing:border-box';
document.body.append(safeProbe);
window.grillSafe=()=>{
 const c=getComputedStyle(safeProbe),[t,r,b,l]=[c.paddingTop,c.paddingRight,c.paddingBottom,c.paddingLeft].map(parseFloat);
 // Turned a quarter clockwise: screen top is the game's left, screen right its top.
 const {w,turned}=window.grillViewport;
 return JSON.stringify(turned?{l:t,t:r,r:b,b:l,w}:{l,t,r,b,w});
};
const splash=document.getElementById('status');
syncTurn();
const phaseText=document.getElementById('phase');
const pct=document.getElementById('percent');
const fill=document.getElementById('fill');
const rail=document.getElementById('rail');
const embers=document.getElementById('embers');
for(let i=0;i<24;i++){
 const spark=document.createElement('i');
 spark.style.left=((i%2?0:65)+Math.random()*34)+'%';
 spark.style.animationDuration=(2.7+Math.random()*3)+'s';
 spark.style.animationDelay=(-Math.random()*6)+'s';
 embers.append(spark);
}
function reportProgress(current,total){
 if(!(total>0))return;
 const value=Math.min(100,Math.floor(current*100/total));
 pct.textContent=value+'%';
 fill.style.width=value+'%';
 rail.setAttribute('aria-valuenow',value);
 if(value===100)phaseText.textContent=window.grillEN?'Preparing the ring':'Готовим ринг';
}
function dismiss(){
 reportProgress(1,1);
 // Let the canvas present its first frames before removing the cover.
 let frames=0,done=false;
 function reveal(){
  if(done)return;
  if(++frames<5)return requestAnimationFrame(reveal);
  done=true;
  const ready=()=>{
   splash.classList.add('playable');
   splash.classList.remove('leaving');
   window.dispatchEvent(new Event('grill-ready'));
  };
  if(matchMedia('(orientation:portrait) and (pointer:fine)').matches)return ready();
  splash.classList.add('leaving');
  setTimeout(ready,450);
 }
 requestAnimationFrame(reveal);
 // Safari may pause animation frames while the phone rotates or changes tabs.
 // Do not leave the loading cover over an engine that has already started.
 setTimeout(()=>{if(!done){frames=5;reveal()}},650);
}
function failed(error){
 console.error(error);
 splash.classList.add('failed');
 const msg=document.getElementById('status-notice');
 msg.style.display='block';
 msg.textContent=(window.grillEN?'The game failed to load. Reload the page.':'Не удалось загрузить игру. Обновите страницу.')+'\\n'+String(error?.message||error);
}
</script>
<script>
(()=>{
 let activated=false;
 function resumeAudio(){
  const ctx=window.grillAudio;
  if(!ctx||ctx.state==='closed')return;
  if(!activated){
   try{if(navigator.audioSession)navigator.audioSession.type='playback'}catch{}
   activated=true;
  }
  if(ctx.state!=='running')ctx.resume().catch(()=>{});
 }
 for(const event of ['touchend','pointerup','mousedown','keydown','click']){
  window.addEventListener(event,resumeAudio,{capture:true,passive:true});
 }
 document.addEventListener('visibilitychange',()=>{
  if(activated&&!document.hidden)resumeAudio();
 });
})();
</script>
<!-- check-updates -->
<script src="index.js" onerror="failed('index.js')"></script>
`;
module.exports=html=>{
 const start=html.indexOf('<div id="status">');
 const end=html.indexOf('<script>',start);
 const config=html.slice(end).match(/const GODOT_CONFIG = .*?;\s*const GODOT_THREADS_ENABLED = .*?;/);
 const tail=html.indexOf('</script>',end);
 if(start<0||!config||tail<0)throw Error('Unexpected Godot HTML template');
 return html.slice(0,start)
 .replace('<title>', '<link rel="preload" as="image" href="faceoff.jpg" fetchpriority="high">\n<title>')
 .replace(/#status, #status-splash,[\s\S]*?<\/style>/,style+'</style>')+content+`
<script>
${config[0]}
try {
 const missing=Engine.getMissingFeatures({threads:GODOT_THREADS_ENABLED});
 if(missing.length)throw Error(missing.join(', '));
 const engine=new Engine(GODOT_CONFIG);
 initialVersionCheck.then(reloading=>{
  if(!reloading)return engine.startGame({onProgress:reportProgress}).then(dismiss);
 }).catch(failed);
} catch(error){failed(error)}
`+html.slice(tail);
};
