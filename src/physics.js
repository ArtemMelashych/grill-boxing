// Coordinates are in metres. Blue starts left. Movement is relative to the ring. Facing is independent of movement.
const DT=1/120,X=4.05,Z=1.94,PI=Math.PI;
const sat=(x,a=0,b=1)=>Math.min(b,Math.max(a,x)),lerp=(a,b,t)=>a+(b-a)*t;
const ease=x=>sat(x)**2*(3-2*sat(x));
const controls=[['KeyW','KeyS','KeyA','KeyD','KeyQ','KeyE','KeyR','KeyZ'],['ArrowUp','ArrowDown','ArrowRight','ArrowLeft','Comma','Period','Slash','Quote']];
const fists=[
 {start:.064,land:.205,end:.427,range:1.51,cost:12,power:8.7},
 {start:.162,land:.352,end:.674,range:1.389,cost:22,power:14.8},
 {start:.176,land:.324,end:.729,range:1.115,cost:25,power:16.5}
];
const dist=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
const point=(x,y,z)=>({x,y,z});
function fighter(i,old){
 const s=1-i*2;
 return {i,s,x:-s*1.65,z:0,dx:s,dz:0,vx:0,vz:0,hp:old?Math.min(100,old.hp+24):100,energy:100,
  damage:old?.damage||[0,0],hit:0,received:old?.received||0,score:0,blocks:0,wins:old?.wins||0,guard:0,held:0,stun:0,broken:0,attack:null,queue:null,
  lean:0,leanV:0,tilt:0,tiltV:0,push:0,walk:0,gait:0,regen:0,down:0,fists:[],feet:[-1,1].map(side=>({x:-s*1.65+side*s*.329,z:-s*side*.2,up:0})),nextFoot:0,active:-1,wind:0,combo:0,lastHit:-5}
}
function moveBoxer(a,b,held,dt,now){
 const k=controls[a.i],get=j=>held.has(k[j])?1:0;
 for(const n of ['stun','broken','regen','hit'])a[n]=Math.max(0,a[n]-dt);
 if(a.attack){a.attack.t+=dt;if(a.attack.t>=fists[a.attack.hand].end)a.attack=null}
 if(a.queue&&now>a.queue.until)a.queue=null;
 // Lost health slowly comes back after 3 s without taking any damage.
 if(a.hp>0&&a.hp<100&&!a.launch&&now-(a.painAt??-9)>3)a.hp=Math.min(100,a.hp+.45*dt);
 const pad=held.pads?.[a.i];
 const blocking=(get(6)||pad?.block)&&!a.attack&&!a.stun&&!a.broken;
 a.held=blocking?a.held+dt:0;
 a.guard=sat(a.guard+dt*(blocking?9:-9));
 const L=Math.max(.001,dist(a,b));
 if(!a.attack||a.attack.t<fists[a.attack.hand].start*.58||a.attack.t>fists[a.attack.hand].land+.055){
  const target=Math.atan2(b.x-a.x,b.z-a.z),yaw=Math.atan2(a.dx,a.dz);
  const delta=Math.atan2(Math.sin(target-yaw),Math.cos(target-yaw));
  // An attacker can lead a turn. A stationary guard must first pivot its feet.
  const steering=a.queue||a.attack||a.gait>.45;
  const rate=steering?10:a.stun?1.1:blocking?1.55:3.1;
  const next=yaw+sat(delta*(1-Math.exp(-dt*(steering?23:blocking?1.43:2.55))),-rate*dt,rate*dt);
  a.dx=Math.sin(next);a.dz=Math.cos(next);
 }
 if(Math.abs(b.x-a.x)>.17)a.s=Math.sign(b.x-a.x);
 if(a.queue&&!a.attack&&!blocking&&!a.stun&&a.guard<.2){
  const hand=a.queue.hand,def=fists[hand];
  if(a.energy>=def.cost){
   a.attack={hand,t:0,done:false,drive:sat((a.vx*a.dx+a.vz*a.dz)*.11,-.13,.19),fatigue:a.energy,
    arc:Math.max(.92,Math.min(def.range,L-.31))};
   a.energy-=def.cost;a.regen=.44;
  }
  a.queue=null;
 }
 if(!a.regen&&!a.attack)a.energy=Math.min(100,a.energy+dt*(blocking?12:20));
 let x=(a.i?-1:1)*(get(3)-get(2)),z=get(1)-get(0);
 if(pad&&(pad.x||pad.z)){x=pad.x;z=pad.z}
 let speed=(a.attack?1.12:blocking?1.46:3.26)*(a.stun?0:1)*(.73+.27*sat(a.energy/28))/Math.max(1,Math.hypot(x,z));
 const planted=a.active<0?1:.86+.14*Math.cos(a.stepT*PI*2);
 const change=(x||z?15:19)*dt*(a.stun?.31:1)*planted;
 const vx=x*speed-a.vx,vz=z*speed-a.vz,f=Math.min(1,change/(Math.hypot(vx,vz)||1));
 a.vx+=vx*f;a.vz+=vz*f;
 if(a.attack){
  let {t,hand}=a.attack,def=fists[hand];
  if(t>=def.start&&t<def.start+dt&&L>1.45){
   const impulse=[1.15,1.35,.72][hand]*sat((L-1.45)/.36);a.vx+=a.dx*impulse;a.vz+=a.dz*impulse
  }
 }
 a.x+=a.vx*dt;a.z+=a.vz*dt;
 // Guard plus a direction: slip the upper body that way (radians of lean).
 const steer=Math.hypot(x,z),slip=blocking&&steer?.34/steer:0,follow=1-Math.exp(-dt*11);
 a.slipX=lerp(a.slipX||0,x*slip,follow);a.slipZ=lerp(a.slipZ||0,z*slip,follow);
 a.leanV+=(-87*a.lean-12*a.leanV)*dt;a.lean+=a.leanV*dt;
 a.tiltV+=(-102*a.tilt-13*a.tiltV)*dt;a.tilt+=a.tiltV*dt;
 a.gait=lerp(a.gait,sat(Math.hypot(a.vx,a.vz)/2.45),dt*16);
 a.walk+=dt*(2+Math.hypot(a.vx,a.vz)*4.3);
}
function constrain(pair,emit){
 const [a,b]=pair;
 for(let j=0;j<8;j++){
  const d=dist(a,b);
  if(d<1.435){
   const nx=d?(b.x-a.x)/d:a.s,nz=d?(b.z-a.z)/d:0,delta=(1.435-d)/2;
   a.x-=nx*delta;a.z-=nz*delta;b.x+=nx*delta;b.z+=nz*delta;
   const impulse=Math.min(0,(b.vx-a.vx)*nx+(b.vz-a.vz)*nz)*.56;
   a.vx+=nx*impulse;a.vz+=nz*impulse;b.vx-=nx*impulse;b.vz-=nz*impulse;
  }
  for(const p of pair)for(const [axis,limit] of [['x',X],['z',Z]]){
   const key='v'+axis;
   if(Math.abs(p[axis])>limit){
    if(Math.abs(p[key])>2.2)emit('rope',p);
    p[axis]=sat(p[axis],-limit,limit);p[key]*=-.29;
   }
  }
 }
}
function footwork(a,dt,emit){
 // Plant the support foot in world space until the swing foot takes the load.
 const stride=.292+.046*a.guard;
 const targets=[-1,1].map(s=>({
  x:a.x+s*(stride*a.dx+.20*a.dz)+a.vx*.085,
  z:a.z+s*(stride*a.dz-.20*a.dx)+a.vz*.085
 }));
 if(a.active<0){
  let i=a.nextFoot;
  if(dist(a.feet[1-i],targets[1-i])>dist(a.feet[i],targets[i])+.18)i=1-i;
  if(dist(a.feet[i],targets[i])>(a.gait>.2?.235:.105)){
   a.active=i;a.stepT=0;a.from={...a.feet[i]};a.nextFoot=1-i
  }
 }
 if(a.active>=0){
  const i=a.active,foot=a.feet[i],to=targets[i];
  a.stepT=sat(a.stepT+dt/(.16-.05*a.gait));
  for(let k of ['x','z'])foot[k]=lerp(a.from[k],to[k],ease(a.stepT));
  foot.up=Math.sin(PI*a.stepT)*.126;
  if(a.stepT===1){a.active=-1;if(a.gait>.52)emit('step',a)}
 }
 for(let i=0;i<2;i++){
  const t=a.feet[i],dx=t.x-a.x,dz=t.z-a.z,len=Math.hypot(dx,dz);
  if(len>.668){t.x=a.x+dx*.668/len;t.z=a.z+dz*.668/len}
 }
}
function pose(a,time){
 const t=a.attack?.t||0,h=a.attack?.hand||0,def=fists[h];
 let ext=t<def.start?0:t<def.land?ease((t-def.start)/(def.land-def.start)):1-ease((t-def.land)/(def.end-def.land));
 if(a.attack?.done){
  const u=a.attack.contact;
  const peak=Math.max(.16,ease((u-def.start)/(def.land-def.start)));
  ext=peak*(1-ease((t-u)/(def.end-u)));
 }
 const upper=h===2,hook=h===1;
 const wind=t<def.start?ease(t/def.start):1-ease((t-def.start)/.11);
 const flex=.027*Math.sin(time*5+a.i*2)+.042*a.gait*Math.cos(a.walk)-a.guard*.098-(upper?.165:hook?.053:.018)*wind+(upper?.105*ext:0)-.24*Math.max(...a.feet.map(f=>f.up));
 const dodge=ease(a.guard)*.322;
 const reach=.068+ext*(h?.228:.148)-wind*.117-a.lean-dodge;
 a.y=.81+flex;a.bend=reach;a.ext=ext;a.wind=wind;
 const drop=a.drop||0;
 const sx=Math.sin(a.slipX||0),sz=Math.sin(a.slipZ||0),sink=1.16*(2-Math.cos(a.slipX||0)-Math.cos(a.slipZ||0));
 a.head=point(a.x+a.dx*reach+1.16*sx,1.97+flex-.41*reach*reach-drop-sink,a.z+a.dz*reach+1.16*sz);
 a.fists=[0,1].map(i=>{
  const side=i?1:-1,active=a.attack&&Number(h!==0)===i;
  const e=active?ext:0;
  let front=.555-.14*side*(1-a.guard)+.025*a.guard-dodge*.81+(active?-wind*.149:0)-a.lean*.69;
  let cross=side*(.418-.224*a.guard)+.038*Math.sin(time*4+a.i);
  const height=1.54-.121*side*(1-a.guard)+flex+.51*a.guard+.024*Math.cos(time*7+i)-drop;
  let y=height;
  if(active){
   const target=2.015-(a.aimDrop||0);
   if(hook){
    // Swing the bent arm out and around, then bring the glove across the cheek.
    const arc=Math.sin(PI*e)*(1-ease((t-(a.attack.contact??def.land))/.135));
    front=lerp(front,a.attack.arc,e)+.235*arc;
    cross=lerp(cross+.18*wind,.055,e)+.46*arc;
    y=lerp(height+.35*wind,target,e)+.145*arc
   }else if(upper){
    front=lerp(front,a.attack.arc,1-(1-e)**2);
    cross=lerp(cross,.043,e);
    y=lerp(height-.23*wind,target+.22,e*e)-.16*Math.sin(PI*e)
   }else{
    front=lerp(.695,def.range,e);cross=lerp(-.418,0,e);
    y=lerp(1.661-drop,target,e)
   }
  }
  return point(a.x+front*a.dx-cross*a.dz+.9*sx,y-.75*sink,a.z+front*a.dz+cross*a.dx+.9*sz)
 })
}
function touch(a,b){
 const s=a.attack;if(!s||s.done)return;
 const d=fists[s.hand];if(s.t<d.start||s.t>d.land+.017)return;
 const p=a.fists[s.hand?1:0],q=b.head;
 const D=Math.hypot(q.x-p.x,q.z-p.z,q.y-p.y);
 const alignment=((a.x-b.x)*b.dx+(a.z-b.z)*b.dz)/dist(a,b);
 const flank=s.hand===1&&alignment<.82;
 const block=b.guard>.67&&!b.broken&&!flank&&alignment>.32&&b.fists.some(g=>Math.hypot(g.x-p.x,g.y-p.y,g.z-p.z)<.49);
 if(s.hand===2&&p.y<q.y-.41)return;
 if(!block&&D>.647)return;
 s.done=true;s.contact=s.t;
 return {a,b,s,d,block,flank,p:{...p},counter:b.attack&&!b.attack.done}
}
// Arcade launch impulse, followed by ballistic motion in metres and seconds.
const rails={x:4.66,z:2.57},outsideFloor=-.66;
function launchKO(a,b,power,hard){
 const lateral=sat((b.vz*a.dx-b.vx*a.dz)*.065,-.19,.19);
 const length=Math.hypot(1,lateral);
 const dx=(a.dx-lateral*a.dz)/length,dz=(a.dz+lateral*a.dx)/length;
 const over=!!hard&&power>=13;
 let speed=hard?5.8:4.7,y=3.64;
 const tx=Math.abs(dx)<1e-6?Infinity:(Math.sign(dx)*rails.x-b.x)/dx;
 const tz=Math.abs(dz)<1e-6?Infinity:(Math.sign(dz)*rails.z-b.z)/dz;
 const range=Math.min(tx,tz),force=sat((power-13)/7);
 if(over){
  // Give the feet enough time to clear the top rope even from the far corner.
  y=8.15+.45*force+.42*sat((range-5)/4);
  const air=(y+Math.sqrt(y*y-2*9.81*outsideFloor))/9.81;
  const carry=range+1.6+.64*force+1.86*ease((range-2.2)/7);
  speed=carry*.15/(1-Math.exp(-.15*air));
 }
 return {over,x:dx*speed,z:dz*speed,y,lift:0,dx,dz,fx:dx,fz:dz,spin:hard?1:-1,
  edge:tx<tz?'x':'z',range,travel:0,landed:false,cleared:false};
}
function flyOut(a,dt,emit){
 const v=a.launch;
 const drag=v.landed?7.4:.15,decay=Math.exp(-drag*dt),k=(1-decay)/drag;
 a.x+=v.x*k;a.z+=v.z*k;v.travel+=Math.hypot(v.x,v.z)*k;
 v.x*=decay;v.z*=decay;
 v.lift+=v.y*dt-4.905*dt*dt;v.y-=9.81*dt;
 if(!v.cleared&&v.travel>=v.range){
  v.cleared=true;emit('clear',v.lift)
 }
 if(v.lift<=outsideFloor){
  if(!v.landed){v.landed=true;emit('land',-v.y)}
  v.lift=outsideFloor;v.y=v.y<-.9?-v.y*.24:0
 }
}
function resolve({a,b,s,d,block,p,counter,flank},time,emit){
 const hard=Number(s.hand!==0),upper=s.hand===2,parry=block&&b.held<.21;
 const closing=(a.vx-b.vx)*a.dx+(a.vz-b.vz)*a.dz;
 let impulse=(block?.88:upper?2.45:hard?3.5:2.17)*sat(1+.058*closing,.8,1.26);
 if(block){
  // A blocked punch still chips a little health, but never knocks out.
  if(!parry&&b.hp>1){b.hp=Math.max(1,b.hp-d.power*.07);b.painAt=time}
  b.blocks++;b.energy=Math.max(0,b.energy-(parry?2:hard?8:4));b.regen=.32;
  if(b.energy===0){b.guard=0;b.broken=.92;b.stun=.43}
  if(parry){a.stun=.235;a.vx-=a.dx*.68;a.vz-=a.dz*.68}
  emit('block',b,p,parry)
 }else{
  const power=d.power*(1+s.drive)*(counter?1.18:1)*(flank?1.14:1)*(.82+.18*sat(s.fatigue/50));
  b.hp=Math.max(0,b.hp-power);b.painAt=time;
  if(!b.hp){
   b.launch=launchKO(a,b,power,hard);
   if(upper)b.launch.y+=.56;
  }
  b.hit=.17;b.received++;b.damage[hard]+=(hard?1.32:1);b.stun=hard?.233:.142;
  b.hurtAt=time;b.hurtHand=hard;b.strike=s.hand;b.flank=flank;
  b.tiltV=upper?.7:hard?5.8:-2.65;b.attack=null;
  a.combo=time-a.lastHit<1.13?a.combo+1:1;a.lastHit=time;
  a.score+=power;emit('hit',b,p,hard)
 }
 const sweep=!block&&s.hand===1?impulse*.44:0;
 b.leanV+=impulse*(upper?2.18:1.42);b.vx+=a.dx*impulse+a.dz*sweep;b.vz+=a.dz*impulse-a.dx*sweep;
 a.vx-=a.dx*.33;a.vz-=a.dz*.33
}
function simulate(pair,keys,time,dt,emit){
 pair.forEach((a,i)=>moveBoxer(a,pair[1-i],keys,dt,time));
 constrain(pair,emit);
 for(const a of pair){footwork(a,dt,emit);pose(a,time)}
 const contacts=pair.map((a,i)=>touch(a,pair[1-i])).filter(Boolean);
 for(const c of contacts)resolve(c,time,emit)
}
if(typeof module!=='undefined')module.exports={fighter,simulate,DT,controls,pose,launchKO,flyOut};

