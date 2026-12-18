const pads=[['W','S','A','D','Q','E','R','Я'],['↑','↓','→','←','<','>','/','Э']],labels=['ГОРЧИЦА','КЕТЧУП'];
const ui=[...document.querySelectorAll('.box')];
ui.forEach((v,i)=>{
 v.innerHTML='<div class="name"><small>P'+(i+1)+'</small>'+labels[i]+'</div><div class="health"><i></i></div><div class="energy"><i></i></div><div class="points"><b></b><b></b><b></b><span></span></div>';
 const h=pads[i],pad=document.createElement('div');pad.className='pad';
 for(const [keys,action] of [[[h[0],h[1]],'По рингу'],[i?[h[3],h[2]]:[h[2],h[3]],'Влево / вправо'],[[h[4]],'Прямой'],[[h[5]],'Хук'],[[h[7]],'Апперкот'],[[h[6]],'Блок']])
  pad.innerHTML+='<div>'+keys.map(k=>'<kbd>'+k+'</kbd>').join('')+'<label>'+action+'</label></div>';
 $('footer').appendChild(pad)
});
const roster=['Сосиска','Огурец','Кабачок','Силя'];
function choose(i,k){
 if(phase!=='intro'&&phase!=='end')return;
 selectModel(i,k);labels[i]=k?roster[k].toUpperCase():i?'КЕТЧУП':'ГОРЧИЦА';
 pair[i].drop=pair[1-i].aimDrop=k===3?.244:0;
 ui[i].querySelector('.name').lastChild.textContent=labels[i];
 ui[i].querySelectorAll('button').forEach((b,j)=>b.setAttribute('aria-pressed',j===k));
}
ui.forEach((v,i)=>{
 const picker=document.createElement('div');picker.className='pick';v.appendChild(picker);
 roster.forEach((name,k)=>{
  const button=document.createElement('button');button.textContent=name;button.onclick=()=>{choose(i,k);button.blur()};
  button.setAttribute('aria-pressed',k===0);picker.appendChild(button)
 })
});
document.body.classList.add('choosing');
let audio,noise,master,cheering,soundOn=true;
function unlock(){
 if(!window.AudioContext)return;
 if(!audio){
  audio=new AudioContext();master=audio.createGain();master.gain.value=soundOn?.59:0;master.connect(audio.destination);
  noise=audio.createBuffer(1,audio.sampleRate*3,audio.sampleRate);const data=noise.getChannelData(0);
  for(let i=0;i<data.length;i++)data[i]=Math.random()*2-1;
  cheering=audio.createGain();cheering.gain.value=.01;cheering.connect(master);
  for(let j=0;j<4;j++){
   let f=audio.createBiquadFilter(),n=audio.createBufferSource();n.buffer=noise;n.loop=true;n.playbackRate.value=.7+j*.17;f.type='bandpass';f.frequency.value=290+249*j;f.Q.value=1+j*1.6;
   n.connect(f).connect(cheering);n.start()
  }
 }
 audio.resume().catch(()=>{})
}
function note(freq,end,duration,vol,delay=0,pan=0){
 if(!audio||!soundOn)return;
 const t=audio.currentTime+delay,g=audio.createGain(),p=audio.createStereoPanner(),o=freq>0?audio.createOscillator():audio.createBufferSource();
 if(freq>0){o.frequency.setValueAtTime(freq,t);o.frequency.exponentialRampToValueAtTime(end,t+duration);o.connect(g)}
 else{const f=audio.createBiquadFilter();f.type='lowpass';f.frequency.value=end;o.buffer=noise;o.connect(f).connect(g)}
 g.gain.setValueAtTime(.0001,t);g.gain.linearRampToValueAtTime(vol,t+.006);g.gain.exponentialRampToValueAtTime(.0001,t+duration);
 p.pan.value=pan;g.connect(p).connect(master);o.start(t);o.stop(t+duration+.01)
}
// A pitched glottal pulse through three moving vowel resonances.
function gruntVoice(b,hard,pan){
 if(!audio||!soundOn)return;
 const t=audio.currentTime+.035,d=b.hp===0?.73:hard?.42:.28;
 const pitch=[261,313,226,284][types[b.i]]*(b.i?.96:1.04)*(.94+Math.random()*.12);
 const voice=audio.createBufferSource(),length=Math.ceil(audio.sampleRate*d);
 const buffer=audio.createBuffer(1,length,audio.sampleRate),samples=buffer.getChannelData(0);
 let cycle=0;
 for(let n=0;n<length;n++){
  const u=n/length;
  const freq=pitch*(1.15+.22*Math.sin(PI*Math.min(1,u*3))-.49*u+.047*Math.sin(39*u));
  cycle=(cycle+freq/audio.sampleRate)%1;
  samples[n]=(2*cycle-1)*(.83+.17*Math.sin(25*u))+.16*(Math.random()-.5);
 }
 voice.buffer=buffer;
 const volume=audio.createGain(),panner=audio.createStereoPanner();
 panner.pan.value=pan;volume.connect(panner).connect(master);
 const amp=hard?.84:.68;
 volume.gain.setValueAtTime(.001,t);volume.gain.linearRampToValueAtTime(amp,t+.027);
 volume.gain.linearRampToValueAtTime(amp*.42,t+d*.44);
 volume.gain.linearRampToValueAtTime(amp*.69,t+d*.64);
 volume.gain.exponentialRampToValueAtTime(.001,t+d);
 for(const [a,z,q,g] of [[hard?730:550,330,4,1.9],[1210,878,6,1.26],[2430,2160,8,.53]]){
  const filter=audio.createBiquadFilter(),gain=audio.createGain();
  filter.type='bandpass';filter.Q.value=q;gain.gain.value=g;
  filter.frequency.setValueAtTime(a*1.41,t);filter.frequency.exponentialRampToValueAtTime(z*1.41,t+d*.85);
  voice.connect(filter).connect(gain).connect(volume)
 }
 voice.start(t)
}
function gong(){
 for(const [f,v] of [[535,.23],[809,.123],[1230,.09],[1620,.05],[2185,.025]])note(f,f*.996,2.1,v);
 note(0,3200,.12,.43)
}
let pair,phase='intro',prior,now=0,elapsed=0,round=1,remaining=60,roundTime=0,freeze=0,shake=0,cheer=0,notice=0,frameTime=0,wait=0,announced=0,loser=-1,ringTime=0;
const held=new Set(),focus={x:0,z:0,d:7.7};
const center=$('#center'),go=$('#go'),pop=$('#note'),status=$('#status');
function menu(tag,title,desc,btn){
 center.hidden=false;$('#eyebrow').textContent=tag;$('h1').innerHTML=title;$('#center p').textContent=desc;go.textContent=btn;go.blur()
}
function restore(recover=false){
 pair=[0,1].map(i=>fighter(i,recover?pair[i]:null));held.clear();
 pair.forEach(a=>{a.drop=types[a.i]===3?.244:0;a.aimDrop=types[1-a.i]===3?.244:0;pose(a,now)});remaining=60;roundTime=0;freeze=0;shake=0;notice=0;pop.textContent='';status.textContent='';loser=-1;
 for(const {m} of drops)scene.remove(m);drops.length=0
}
function countdown(){
 lastAction=lastWord=now;
 callFight('round'+round,true,.05);
 document.body.classList.remove('choosing');phase='count';center.hidden=true;wait=3;announced=0;pop.style.top='37%';held.clear()
}
function start(){
 unlock();
 if(phase==='pause'){phase=prior;center.hidden=true;return}
 if(!['intro','end'].includes(phase))return;
 round=1;restore();countdown()
}
function pause(){
 if(phase==='pause'){start();return}
 if(!['fight','count','break'].includes(phase))return;
 prior=phase;phase='pause';held.clear();quiet();stopVoice();
 menu('РАУНД '+round+' / 3','ПАУЗА','Продолжить бой с того же момента','ПРОДОЛЖИТЬ　▶')
}
function sound(){soundOn=!soundOn;if(!soundOn){quiet();stopVoice()}if(master)master.gain.value=soundOn?.59:0;$('#sound').classList.toggle('off',!soundOn);$('#sound').textContent=soundOn?'Звук вкл':'Без звука'}
function full(){if(document.fullscreenElement)document.exitFullscreen();else document.documentElement.requestFullscreen()?.catch(()=>{})}
go.onclick=start;$('#sound').onclick=sound;$('#pause').onclick=pause;$('#full').onclick=full;
function bind(e){
 if(e.key==='я'||e.key==='Я')return 'KeyZ';
 if(e.key==='э'||e.key==='Э')return 'Quote';
 if(e.code==='Slash'||e.code==='NumpadDivide')return 'Slash';
 if(e.code==='IntlBackslash')return e.shiftKey?'Period':'Comma';
 return ({'<':'Comma','>':'Period','/':'Slash',',':'Comma','.':'Period','NumpadDivide':'Slash'})[e.key]||e.code
}
const processed=new WeakSet();
function pressKey(e){
 if(processed.has(e))return;
 processed.add(e);
 const k=bind(e);
 if(k==='KeyC'){if(!e.repeat&&!e.ctrlKey&&!e.metaKey)toggleCommentary();return}
 if(!controls.flat().includes(k)&&!['KeyM','Escape','KeyF','Enter','Space','KeyP'].includes(k))return;
 e.preventDefault();if(e.repeat)return;
 if(k==='KeyM')return sound();if(k==='KeyF')return full();
 if(k==='Escape'||k==='KeyP')return pause();if(k==='Enter'||k==='Space')return start();
 if(['intro','end'].includes(phase)){
  for(let i=0;i<2;i++){
   const j=controls[i].indexOf(k);
   if(j===2||j===3)choose(i,(types[i]+(j===2?-1:1)*(i?-1:1)+roster.length)%roster.length)
  }
  return
 }
 if(phase!=='fight'&&phase!=='count')return;
 held.add(k);
 if(phase==='fight')for(let i=0;i<2;i++){
  const index=controls[i].indexOf(k);
  if([4,5,7].includes(index))pair[i].queue={hand:index===7?2:index-4,until:now+.18}
 }
}
function releaseKey(e){if(processed.has(e))return;processed.add(e);held.delete(bind(e));held.delete(e.code)}
function blurGame(){held.clear();if(['fight','count','break'].includes(phase))pause()}
function event(type,b,p,hard){
 const pan=sat(b.x*.13,-.7,.7);
 if(type==='step'){note(0,370,.078,.115,0,pan);return}
 if(type==='rope'){note(142,54,.36,.15);cheer=.67;return}
 commentaryEvent(type,b,hard);
 if(type==='block'){
  note(0,1250,.19,.52,0,pan);note(224,85,.142,.16);shake=.026;freeze=.029;
  status.textContent=b.broken?'ЗАЩИТА ПРОБИТА':hard?'ТОЧНЫЙ БЛОК':'БЛОК';notice=.46;return
 }
 if(fighterVoice?.boxer!==b)gruntVoice(b,hard,pan);
 spray(b,p,hard,false);shake=hard?.123:.069;freeze=hard?.082:.047;cheer=1;
 note(0,hard?2200:3600,.154,.75,0,pan);note(hard?132:181,43,.245,.47,0,pan);
 note(0,940,.29,.26,.038,pan);
 const winner=pair[1-b.i];
 const move=b.flank?'ХУК СБОКУ':['ЛЕВЫЙ ПРЯМОЙ','ПРАВЫЙ ХУК','АППЕРКОТ'][b.strike];
 status.textContent=move+(winner.combo>1?'　× '+winner.combo:'');notice=.59
}
function result(idx,ko=false){
 callFight(idx<0?'draw':'win'+idx,true,.39);
 document.body.classList.add('choosing');phase='end';held.clear();pop.textContent='';status.textContent='';cheer=1;gong();
 const score=pair.map(a=>a.wins).join(' : ');
 menu(ko?'НОКАУТ　·　РАУНД '+round:'РЕШЕНИЕ СУДЕЙ　·　'+score,idx<0?'НИЧЬЯ':'<em>'+labels[idx]+'</em><br>ПОБЕЖДАЕТ','Чистые попадания　 '+pair[1].received+' : '+pair[0].received+'　 ·　 Раунды　'+score,'РЕВАНШ　↵')
}
function tick(){
 if(phase==='pause')return;
 now+=DT;shake*=.895;cheer=Math.max(0,cheer-DT*.56);
 if(freeze>0){freeze-=DT;return}
 if(phase==='intro'){
  for(const a of pair){a.x=-a.s*1.83;a.feet.forEach((f,j)=>f.x=a.x+(j?1:-1)*a.s*.33);pose(a,now)}
 }else if(phase==='count'){
  wait-=DT;const n=Math.ceil(wait);
  if(n!==announced&&n>0){announced=n;note(520,510,.17,.22);pop.textContent=n}
  if(wait<=0){phase='fight';pop.style.top='20%';pop.textContent='БОЙ!';gong();cheer=.92}
 }else if(phase==='fight'){
  if(roundTime>.63)pop.textContent='';
  remaining=Math.max(0,remaining-DT);roundTime+=DT;notice-=DT;if(notice<=0)status.textContent='';
  simulate(pair,held,now,DT,event);
  if(remaining<=10&&remaining+DT>10)callFight('endtime');
  if(remaining>12&&now-Math.max(lastAction,lastWord)>9)callFight('idle');
  for(const a of pair)if(a.attack&&a.attack.t===0)note(0,1100,.22,.145,.05);
  if(pair.some(a=>a.hp<=0)){
   callFight('ko',true,.24);
   loser=pair.findIndex(a=>a.hp<=0);phase='ko';wait=0;pop.textContent='НОКАУТ!';status.textContent='';held.clear();cheer=1.5;freeze=.124;return
  }
  if(remaining<=0){
   const diff=pair[0].score-pair[1].score;if(Math.abs(diff)>.001)pair[diff>0?0:1].wins++;
   if(round===3){
    const d=pair[0].wins-pair[1].wins||pair[1].received-pair[0].received;
    result(d===0?-1:d>0?0:1)
   }else{
    phase='break';wait=3.3;held.clear();gong();callFight('bell',true,.31);pop.textContent='ПЕРЕРЫВ';status.textContent=(Math.abs(diff)<.001?'Ничья':labels[diff>0?0:1]+' берёт раунд')+'　·　+24 здоровья';
   }
  }
 }else if(phase==='break'){
  if((wait-=DT)<0){round++;restore(true);countdown()}
 }else if(phase==='ko'){
  wait+=DT;
  for(const a of pair)if(!a.hp){
   a.down=wait;
   const v=a.launch;
   if(v.over){
    flyOut(a,DT,(kind,strength)=>{
     if(kind==='clear'){
      pop.textContent='ЗА КАНАТЫ!';cheer=1.6;note(0,1480,.37,.31);
     }else{
      note(117,29,.57,.84);note(0,480,.46,.74);shake=.019*strength;cheer=1.65;
     }
    });
    continue
   }
   v.y-=11.4*DT;v.lift+=v.y*DT;
   if(v.lift<0){
    if(v.y<-2){note(99,34,.5,.75);note(0,350,.43,.85);shake=.136;cheer=1.45}
    v.lift=0;v.y=v.y<-1?-.22*v.y:0;
   }
   for(const [axis,limit] of [['x',X],['z',Z]]){
    a[axis]+=v[axis]*DT;
    if(Math.abs(a[axis])>limit){a[axis]=sat(a[axis],-limit,limit);v[axis]*=-.36;shake=.065}
    v[axis]*=Math.exp(-(v.lift>0?2.55:9)*DT)
   }
   if(!v.plan||wait<.4){
    let best=-Infinity;
    for(let n=0;n<72;n++){
     const x=Math.cos(n*PI/36),z=Math.sin(n*PI/36);
     const room=Math.max(0,Math.abs(a.x+x*1.92)-4.21)+Math.max(0,Math.abs(a.z+z*1.92)-2.11);
     const score=x*v.dx+z*v.dz-4*room+(v.plan?.42:0)*(x*(v.fx||0)+z*(v.fz||0));
     if(score>best){best=score;v.next=[x,z]}
    }
    [v.fx,v.fz]=v.next;v.plan=true
   }
  }else{
   a.attack=null;a.guard=0;a.lean*=.91;a.ext=0;pose(a,now);
   for(const f of a.fists)f.y+=ease((wait-.32)/.5)*.81
  }
  if(wait>(pair.some(a=>a.launch?.over)?3.35:2.75))result(pair.every(a=>a.hp===0)?-1:1-loser,true)
 }
}
function resize(){
 const w=view.domElement.clientWidth,h=view.domElement.clientHeight;
 camera.aspect=w/h;camera.updateProjectionMatrix();view.setPixelRatio(Math.min(devicePixelRatio,touchMode?1.5:1.55,Math.sqrt((touchMode?1120000:2350000)/(w*h))));view.setSize(w,h,false)
}
window.onresize=resize;resize();restore();
menu('ДВА ИГРОКА　·　3 РАУНДА ПО 60 СЕКУНД','ГРИЛЬ<br><em>БОКС</em>','Выбор бойцов　 A D　 /　 ← →','НАЧАТЬ БОЙ　↵');
initTouch();resize();
$('#load').hidden=true;
function frame(stamp,delta){
 const dt=Math.min(.1,delta/1000);elapsed+=dt*(phase==='ko'&&wait<.66?.66:1);
 while(elapsed>=DT){tick();elapsed-=DT}
 touchPhase();
 for(let i=0;i<2;i++){
  const a=pair[i],v=ui[i];v.querySelector('.health i').style.width=a.hp+'%';
  v.querySelector('.energy i').style.width=a.energy+'%';
  v.querySelector('.points span').textContent=' '+Math.ceil(a.hp)+' HP';
  v.querySelectorAll('b').forEach((el,k)=>el.classList.toggle('on',a.wins>k))
 }
 const s=Math.ceil(remaining);$('#timer').textContent=Math.floor(s/60)+':'+String(s%60).padStart(2,'0');$('#round').textContent='РАУНД '+round+' / 3';
 if(cheering)cheering.gain.setTargetAtTime(phase==='pause'?.001:(.039+cheer*.176)*(announcer?.4:1),audio.currentTime,.11);
 animateScene(phase==='pause'?0:dt,now,pair,focus,shake,cheer);
}
class Bout extends Phaser.Scene{
 constructor(){super('Bout')}
 create(){
  this.input.keyboard.on('keydown',pressKey);
  this.input.keyboard.on('keyup',releaseKey);
  this.game.events.on(Phaser.Core.Events.BLUR,blurGame);
  this.input.keyboard.addCapture([32,37,38,39,40,191,188,190]);
 }
 update(time,delta){frame(time,delta)}
}
const game=new Phaser.Game({type:Phaser.HEADLESS,width:1,height:1,parent:null,banner:false,
 audio:{noAudio:true},input:{mouse:false,touch:false,keyboard:true},fps:{smoothStep:false},scene:[Bout]});
