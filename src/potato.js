function makePotato(body,shorts,i){
 const obj=group(body);obj.visible=false;
 const cv=document.createElement('canvas');cv.width=1024;cv.height=512;
 const c=cv.getContext('2d');
 c.fillStyle='#be843e';c.fillRect(0,0,1024,512);
 let seed=5;
 const rnd=()=>((seed=seed*16807%2147483647)/2147483647);
 for(let n=0;n<15000;n++){
  c.fillStyle=n%2?'#ffcd7973':'#682b143b';
  c.fillRect(rnd()*1024,rnd()*512,1+rnd()*3,1+rnd()*2)
 }
 for(let n=0;n<130;n++){
  const x=rnd()*1024,y=rnd()*512;
  const r=3+8*rnd(),g=c.createRadialGradient(x,y,0,x,y,r);
  g.addColorStop(0,'#5c260cd9');g.addColorStop(.38,'#864317b3');g.addColorStop(1,'#b5722100');
  c.fillStyle=g;c.fillRect(x-r,y-r,2*r,2*r);
 }
 const map=new T.CanvasTexture(cv);map.colorSpace=T.SRGBColorSpace;
 const peel=new T.MeshPhongMaterial({map,bumpMap:map,bumpScale:.036,shininess:14});
 const g=new T.SphereGeometry(1,64,48),pos=g.attributes.position;
 for(let j=0;j<pos.count;j++){
  const x=pos.getX(j),y=pos.getY(j),z=pos.getZ(j),w=1+.032*Math.sin(6*x+4*y)*Math.cos(6*z)-.08*y;
  pos.setXYZ(j,.52*x*w,.62*y+1.064,.45*z*w)
 }
 g.computeVertexNormals();mesh(obj,g,peel);
 for(const s of [-1,1]){
  ell(obj,peel,.481*s,1.05,0,.108,.146,.069);
  ell(obj,0x964419,.50*s,1.05,.048,.057,.086,.029);
  for(let n=0;n<3;n++)ell(obj,0x8c4d1f,s*(.32+n*.036),.96+.025*(n%2),.348-n*.048,.015)
 }
 ell(obj,peel,0,1.018,.464,.107,.081,.084);
 const crown=group(obj,0,1.548,0);crown.rotation.z=-.079;
 const gilded=mat(0xffcb43,0,92),pink=mat(0xff2571,0,112),pearl=mat(0xfff8ec,0,78);
 drum(crown,gilded,0,.065,0,.32,.13,.348);
 band(crown,gilded,0,.318,.023);band(crown,gilded,.13,.35,.018);
 for(let n=0;n<8;n++){
  const arch=group(crown);arch.rotation.y=n*PI/4;
  const h=n===0?.493:n%2?.31:.384;
  for(const s of [-1,1])line(arch,gilded,[[s*.134,.13,.319],[s*.078,.186,.344],[s*.025,h-.083,.38],[0,h,.391]],.022);
  ell(arch,pearl,0,h,.39,.039);
  ell(arch,n%2?pearl:pink,0,.066,.345,.035,.043,.021);
  if(n%2===0){
   const gem=mesh(arch,new T.OctahedronGeometry(1),pink,0,n===0?.249:.223,.374);
   gem.scale.set(.075,n===0?.127:.088,.052);
   ell(arch,pearl,-.016,gem.position.y+.031,.414,.011)
  }
 }
 const tufts=[];
 const shirt=group(obj);
 const cotton=mat(0xfff8d9,13,12);
 const belly=ell(shirt,cotton,0,.34,.066,.646,.487,.591);
 const collar=band(shirt,white,.70,.412,.028);collar.scale.y=.94;
 for(const s of [-1,1]){
  line(shirt,cotton,[[.34*s,.56,.403],[.371*s,.712,.288],[.418*s,.793,0],[.355*s,.663,-.281],[.35*s,.43,-.4]],.067);
  const tuft=group(obj);tufts.push({tuft,bend:0,speed:0});
  for(let n=0;n<23;n++){
   const h=.08+rnd()*.102,b=(rnd()-.5)*.152,spread=(rnd()-.5)*.082;
   const strand=line(tuft,[0x412312,0x30190e,0x59311b][n%3],[[0,0,b],[s*.051,-.04,b+spread*.3],[s*h*.77,-.085,b+spread],[s*h,-.092+rnd()*.051,b+spread*1.25]],.009+rnd()*.005,8);
   const attr=strand.geometry.attributes.position;
   for(let j=5;j<=8;j++){
    const mid=V();
    for(let k=0;k<8;k++)mid.add(V().fromBufferAttribute(attr,j*9+k));
    mid.multiplyScalar(.125);
    for(let k=0;k<=8;k++){
     const idx=j*9+k,p=V().fromBufferAttribute(attr,idx).lerp(mid,(j-4)*.231);
     attr.setXYZ(idx,p.x,p.y,p.z)
    }
   }
   strand.geometry.computeVertexNormals()
  }
 }
 const sauce=mat(0xa61006,0,47);
 function spot(x,y,r,h){
  const z=.066+.591*Math.sqrt(Math.max(.01,1-(x/.646)**2-((y-.34)/.487)**2));
  const drop=ell(shirt,sauce,x,y,z,r,h,.012);
  drop.rotation.set(-Math.asin((y-.34)/.487),Math.asin(x/.646),0,'YXZ')
 }
 for(const [x,y,size] of [[-.19,.49,.108],[.16,.29,.097],[.31,.53,.051],[-.37,.23,.043],[-.52,.38,.07],[.52,.36,.065]]){
  spot(x,y,size,size*.78);
  for(let k=0;k<22;k++)spot(x+(rnd()-.5)*size*3,y+(rnd()-.5)*size*2.35,.007+rnd()*.022,.011+rnd()*.026);
  for(let k=0;k<14;k++)spot(x+.009*Math.sin(k*.42),y-k*.012,.013+.006*Math.cos(k*.47),.019)
 }
 const tag=group(shorts);tag.visible=false;
 const badge=document.createElement('canvas');badge.width=512;badge.height=144;
 const ctx=badge.getContext('2d');
 ctx.fillStyle=i?'#ac1125':'#0640ad';ctx.fillRect(0,0,512,144);
 ctx.strokeStyle='#ffcb48';ctx.lineWidth=7;ctx.strokeRect(4,4,504,136);
 ctx.textAlign='center';ctx.font='1000 126px Arial';ctx.fillStyle='#fff9de';ctx.fillText('СИЛЯ',256,116,458);
 const nameTex=new T.CanvasTexture(badge);nameTex.colorSpace=T.SRGBColorSpace;nameTex.anisotropy=8;
 mesh(tag,new T.CylinderGeometry(.476,.48,.218,48,1,true,PI-.98,1.96),new T.MeshBasicMaterial({map:nameTex}),0,.704,0);
 return {obj,peel,tag,belly,tufts}
}
function moveTuft(m,j,a,shoulder,elbow,dt){
 const t=m.potato.tufts[j],s=j?1:-1;
 const local=m.body.worldToLocal(shoulder.clone());
 const swing=sat((elbow.y-shoulder.y+.48)/.53);
 const target=.12+.71*swing+.13*a.gait*Math.sin(a.walk)+a.hit;
 for(let time=0;time<dt;time+=DT){
  const step=Math.min(DT,dt-time);
  t.speed+=((target-t.bend)*148-16*t.speed)*step;
  t.bend+=t.speed*step
 }
 const dir=Math.atan2(local.x,local.z-.066);
 const radius=.56;
 t.tuft.position.set(Math.sin(dir)*radius,.5+.093*swing,.066+Math.cos(dir)*radius*.91);
 t.tuft.rotation.set(0,dir-s*PI/2,s*(t.bend-.38),'YXZ');
 t.tuft.scale.set(.66+.56*t.bend,.84+.2*t.bend,.94)
}
