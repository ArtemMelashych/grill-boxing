const fs=require('node:fs'),path=require('node:path');
const digest=data=>require('node:crypto').createHash('sha256').update(data).digest('hex').slice(0,16);
const version=file=>digest(fs.readFileSync(file));
const src=process.argv[2]||'../grill-godot/mobile/build/web';
for(const file of ['index.js','index.pck','index.wasm','index.apple-touch-icon.png','index.icon.png','index.png','index.audio.position.worklet.js','index.audio.worklet.js']){
 fs.copyFileSync(path.join(src,file),file);
}
// Capture the engine's own context so a direct iOS gesture can resume it.
const js=fs.readFileSync('index.js','utf8');
const hook='GodotAudio.ctx=ctx;';
const size='width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)';
const point='computePosition:function(evt,rect){const canvas=GodotConfig.canvas;';
const ratio='getPixelRatio:function(){return GodotDisplayScreen.hidpi?window.devicePixelRatio||1:1}';
if(!js.includes(hook)||!js.includes('return fetch(file).then')||!js.includes(size)||!js.includes(point)||!js.includes(ratio))throw Error('Check the integration for this Godot version');
const versions=Object.fromEntries(['index.pck','index.wasm','index.audio.worklet.js','index.audio.position.worklet.js'].map(file=>[file,version(file)]));
// Only change request URLs. The Godot virtual filesystem needs the original pack name.
// A phone held upright renders the landscape frame turned 90 degrees (see intro.cjs), so swap the size and map touches back.
fs.writeFileSync('index.js',js.replace(hook,hook+'window.grillAudio=ctx;')
 .replace(size,'const frame=window.grillViewport;width=Math.round(frame.w*scale);height=Math.round(frame.h*scale)')
 // Phones report 3x pixel density; 2x looks the same at arm's length and fills less than half the pixels.
 .replace(ratio,'getPixelRatio:function(){return GodotDisplayScreen.hidpi?Math.min(2,window.devicePixelRatio||1):1}')
 .replace(point,point+'if(window.grillTurn&&window.grillTurn())return[(evt.clientY-rect.y)*canvas.width/rect.height,(rect.x+rect.width-evt.clientX)*canvas.height/rect.width];')
 .replace('return fetch(file).then',`const revisions=${JSON.stringify(versions)};
		return fetch(revisions[file]?file+'?v='+revisions[file]:file).then`)
 .replace(/(\$\{loadPath\}\.audio(?:\.position)?\.worklet\.js)/g,match=>match+'?v='+versions[match.replace('${loadPath}','index')]));
const html=fs.readFileSync(path.join(src,'index.html'),'utf8').replace('lang="en"','lang="ru"').replace('initial-scale=1.0">','initial-scale=1.0, viewport-fit=cover">').replace('</head>',`
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Grill Boxing">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="theme-color" content="#101428">
<link rel="manifest" href="game.webmanifest">
<style>
body{background:#101428;overscroll-behavior:none}
#screen{position:fixed;left:calc(50% - min(20vh,11.25vw));top:calc(min(7vh,3.94vw) + 1px);transform:translate(-50%,-50%);border:1px solid #ffffff55;border-radius:23%;background:#101428f5;width:min(8.35vh,4.7vw);height:min(8.35vh,4.7vw);padding:min(1.7vh,.95vw);color:#ffcc49;cursor:pointer;touch-action:manipulation}
#screen svg{display:block;width:100%;height:100%}
#screen:before{content:"";position:absolute;inset:-5px}
@media (orientation:portrait),(display-mode:standalone){#screen{display:none}}
#help{width:min(78vw,395px);max-height:70vh;background:#101428;color:#fff6df;font:17px/1.45 system-ui;border:1px solid #ffc245;border-radius:20px;padding:24px}
#help::backdrop{background:#060916cc}
#help strong{font-size:21px;color:#ffcc49}
#help button{width:100%;font:bold 17px system-ui;color:#101428;background:#ffcc49;border:none;border-radius:12px;padding:12px}
</style></head>`).replace('</body>',`
<button hidden id="screen" aria-label="На весь экран" title="На весь экран"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6"><path d="M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15"/></svg></button>
<dialog id="help"><strong>Игра без панелей Safari</strong><p>На iPhone откройте страницу в Safari, нажмите «Поделиться» и выберите «На экран Домой». Включите «Открывать как веб-приложение», если есть такой переключатель.</p><p>Нажмите «Добавить» и запускайте игру с новой иконки.</p><form method="dialog"><button>Понятно</button></form></dialog>
<script>
(()=>{
 const btn=document.getElementById('screen'),root=document.documentElement;
 if(window.grillEN){
  const help=document.getElementById('help');
  help.querySelector('strong').textContent='Play without the Safari bars';
  const p=help.querySelectorAll('p');
  p[0].textContent='On iPhone, open this page in Safari, tap Share and choose Add to Home Screen. Turn on Open as Web App if you see that switch.';
  p[1].textContent='Tap Add and start the game from the new icon.';
  help.querySelector('button').textContent='Got it';
 }
 if(navigator.maxTouchPoints&&document.fullscreenEnabled&&!matchMedia('(display-mode:fullscreen)').matches){
  window.addEventListener('pointerup',async e=>{
   if(!e.isTrusted||btn.contains(e.target)||document.fullscreenElement)return;
   try{await root.requestFullscreen({navigationUI:'hide'});await screen.orientation.lock('landscape')}catch{}
  },{once:true,passive:true});
 }
 const ready=()=>{if(!navigator.standalone)btn.hidden=false};
 if(document.getElementById('status').classList.contains('playable'))ready();
 else window.addEventListener('grill-ready',ready,{once:true});
 btn.onclick=async()=>{
  try{
   if(document.fullscreenElement||document.webkitFullscreenElement){
    await (document.exitFullscreen||document.webkitExitFullscreen).call(document);
   }else{
    await (root.requestFullscreen||root.webkitRequestFullscreen).call(root);
    try{await screen.orientation.lock('landscape')}catch{}
   }
  }catch{document.getElementById('help').showModal()}
  btn.blur()
 };
 function update(){
  const active=!!(document.fullscreenElement||document.webkitFullscreenElement);
  btn.title=window.grillEN?(active?'Exit full screen':'Full screen'):(active?'Выйти из полного экрана':'На весь экран');
  btn.setAttribute('aria-label',btn.title);
  btn.querySelector('path').setAttribute('d',active?'M9 3V9H3M21 9H15V3M15 21V15H21M3 15H9V21':'M3 9V3H9M15 3H21V9M21 15V21H15M9 21H3V15');
 }
 document.addEventListener('fullscreenchange',update);
 document.addEventListener('webkitfullscreenchange',update);
})();
</script></body>`);
const shell=require('./intro.cjs')(html)
 .replace('<!-- check-updates -->',()=>'<script>\n'+fs.readFileSync('updates.js','utf8')+'\n</script>')
 .replaceAll('faceoff.jpg','faceoff.jpg?v='+version('faceoff.jpg'))
 .replaceAll('portrait.jpg','portrait.jpg?v='+version('portrait.jpg'))
 .replace('src="index.js"','src="index.js?v='+version('index.js')+'"');
const build=digest(shell.replaceAll('\r\n','\n'));
if(!shell.includes('__GRILL_BUILD__'))throw Error('Missing update check');
fs.writeFileSync('index.html',shell.replace('__GRILL_BUILD__',build));
fs.writeFileSync('version.json',JSON.stringify({build})+'\n');
fs.writeFileSync('game.webmanifest',JSON.stringify({name:'Grill Boxing',short_name:'Grill Boxing',lang:'ru',scope:'./',start_url:'./',display:'fullscreen',display_override:['fullscreen','standalone'],orientation:'landscape',background_color:'#101428',theme_color:'#101428',icons:[{src:'index.icon.png',sizes:'512x512',type:'image/png'}]},null,2));
