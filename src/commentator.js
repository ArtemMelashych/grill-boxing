let commentaryOn=true,announcer=null,nextCall=0,lastAction=0,lastWord=0;
const lastClip={},clips=new Map();
let fighterVoice=null;
const bags={},cursing=["sausage","pickle","squash","potato"];
function stopVoice(){
 if(!fighterVoice)return;
 fighterVoice.gain.gain.setTargetAtTime(.0001,audio.currentTime,.009);
 fighterVoice.node.stop(audio.currentTime+.04);fighterVoice=null
}
function protest(b){
 if(!audio||!soundOn)return;
 const key=cursing[types[b.i]],bag=bags[key]??=[];
 if(fighterVoice&&audio.currentTime<fighterVoice.until-.21)return;
 quiet();stopVoice();
 if(!bag.length){
  bag.push(...voices[key].keys());
  for(let j=bag.length-1;j>0;j--){
   const k=Math.floor(Math.random()*(j+1));[bag[k],bag[j]]=[bag[j],bag[k]]
  }
  if(bag.at(-1)===lastClip[key])bag.unshift(bag.pop())
 }
 const node=audio.createBufferSource(),gain=audio.createGain(),pan=audio.createStereoPanner();
 node.buffer=clip(key,lastClip[key]=bag.pop());
 node.playbackRate.value=[1.64,1.84,1.49,1.71][types[b.i]]*(b.i?.975:1.025)*(.98+Math.random()*.04);
 pan.pan.value=sat(b.x*.16,-.65,.65);
 gain.gain.value=1.2;node.connect(gain).connect(pan).connect(master);
 const start=audio.currentTime+.14,until=start+node.buffer.duration/node.playbackRate.value;
 fighterVoice={node,gain,start,until,boxer:b};
 node.onended=()=>{if(fighterVoice?.node===node)fighterVoice=null};
 node.start(start);nextCall=until+.16
}
function quiet(){
 if(announcer){
  const old=announcer,t=audio.currentTime;
  old.gain.gain.setTargetAtTime(.0001,t,.009);
  old.node.stop(t+.04);announcer=null
 }
 nextCall=0
}
function callFight(key,priority=false,delay=.14){
 if(!audio||!soundOn||!commentaryOn||phase==='pause')return;
 const t=audio.currentTime;
 if(fighterVoice)delay=Math.max(delay,fighterVoice.until-t+.09);
 if(!priority&&(t<nextCall||announcer))return;
 quiet();
 const lines=voices[key],count=lines.length;
 let i=Math.floor(Math.random()*count);
 if(i===lastClip[key])i=(i+1)%count;
 lastClip[key]=i;
 const node=audio.createBufferSource(),gain=audio.createGain();
 node.buffer=clip(key,i);node.playbackRate.value=1.026;
 gain.gain.value=1.04;node.connect(gain).connect(master);
 announcer={node,gain};node.onended=()=>{if(announcer?.node===node)announcer=null};
 node.start(t+delay);nextCall=t+delay+node.buffer.duration+(priority?.28:.93);lastWord=now
}
function clip(key,i){
 const id=key+'-'+i;
 if(!clips.has(id)){
  const s=atob(voices[key][i]),b=audio.createBuffer(1,s.length/2,22050),samples=b.getChannelData(0);
  for(let n=0;n<s.length;n+=2)samples[n>>1]=((s.charCodeAt(n)|(s.charCodeAt(n+1)<<8))<<16>>16)/32768;
  clips.set(id,b)
 }
 return clips.get(id)
}
function commentaryEvent(type,b,hard){
 lastAction=now;
 if(type==='hit'&&(hard||Math.random()<.34))protest(b);
 if(!b.hp)return;
 if(type==='block')return callFight(b.broken?'broken':hard?'parry':'block');
 const a=pair[1-b.i];
 const key=b.hp<21?'hurt':a.combo>=2?'combo':Math.abs(b.x)>3.84||Math.abs(b.z)>1.8?'rope':
  types[a.i]!==3&&(a.i+b.received)%3===1?'hero'+types[a.i]:hard?'power':'jab';
 callFight(key,hard&&fighterVoice?.boxer===b,.24)
}
function toggleCommentary(){
 commentaryOn=!commentaryOn;
 if(!commentaryOn)quiet();
 const b=$('#commentary');b.setAttribute('aria-pressed',String(commentaryOn));
 b.title='Комментатор '+(commentaryOn?'включён':'выключен')+' (C)';
 b.blur()
}
$('#commentary').onclick=toggleCommentary;
