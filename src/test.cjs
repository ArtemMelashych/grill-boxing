const fs=require("fs"),assert=require('node:assert/strict');
const {fighter,simulate,DT}=require('./physics.js');
function attack(x,h,guard=false,dodge=false){
 let pair=[fighter(0),fighter(1)],events=[],keys=new Set(guard?['Slash']:dodge?['ArrowUp']:[]);
 pair[0].x=-x/2;pair[1].x=x/2;
 pair[0].queue={hand:h,until:1};
 for(let i=0;i<95;i++)simulate(pair,keys,i*DT,DT,t=>events.push(t));
 return events.filter(t=>t==='hit'||t==='block').join()
}
for(let h=0;h<2;h++){
 for(let x of [1.435,1.6,1.9,2]){
 assert.equal(attack(x,h),'hit');
 assert.equal(attack(x,h,true),'block');
 }
 assert.equal(attack(2.8,h),'')
}
assert.equal(attack(2.14,1),'hit');
assert.equal(attack(2.14,1,false,true),'');
assert.equal(attack(1.55,2),'hit');
assert.equal(attack(1.55,2,true),'block');
assert.equal(attack(2.05,2),'');
for(const side of ['KeyW','KeyS']){
 const a=fighter(0),b=fighter(1);
 a.x=-1.52;b.x=0;
 for(let n=0;n<160;n++){
  const keys=new Set(['Slash']);
  if(n<64)keys.add(side);
  if(n>15&&n<90)keys.add('KeyD');
  if(n===90)a.queue={hand:1,until:2};
  simulate([a,b],keys,n*DT,DT,()=>{});
 }
 assert.equal(b.flank,true);
 assert.equal(b.received,1);
 assert.equal(b.blocks,0);
}
for(const h of [0,1]){
 const pair=[fighter(0),fighter(1)],keys=new Set(['Slash']);
 let count=0;
 for(let i=0;i<350;i++){
  if([40,145,250].includes(i)){
   pair[0].x=-.85;pair[1].x=.85;
   pair[0].queue={hand:h,until:5}
  }
  const before=pair[1].energy;
  simulate(pair,keys,i*DT,DT,type=>{
   if(type==='block'){
    count++;
    assert.ok(Math.abs(Math.min(100,before+12*DT)-pair[1].energy-(h?8:4))<1e-6);
    assert.ok(pair[1].energy>pair[0].energy)
   }
  })
 }
 assert.equal(count,3);assert.ok(pair[1].hp<100&&pair[1].hp>96,"blocked punches chip only a little");
}
for(const i of [0,1]){
 const pair=[fighter(0),fighter(1)],a=pair[i],b=pair[1-i];
 b.x=0;let t=0;
 const step=(key,n)=>{for(let k=0;k<n;k++){
  t+=DT;simulate(pair,new Set(key?[key]:[]),t,DT,()=>{});
  assert.ok(Math.hypot(a.x-b.x,a.z-b.z)>1.434)
 }};
 const up=i?'ArrowUp':'KeyW',down=i?'ArrowDown':'KeyS',across=i?'ArrowLeft':'KeyD',back=i?'ArrowRight':'KeyA';
 step(up,68);step(null,28);step(across,122);step(null,28);step(down,62);step(null,26);
 assert.ok(a.x*a.s<0&&a.s===(i?1:-1));
 a.queue={hand:0,until:t+.2};step(null,90);assert.equal(b.received,1);
 b.x=0;b.z=0;
 step(down,71);step(null,28);step(back,122);step(null,28);step(up,65);step(null,26);
 assert.ok(a.s===(i?-1:1)&&Math.abs(a.z)<.42);console.log('360 OK',i);
}
