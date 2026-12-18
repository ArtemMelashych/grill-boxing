const $=q=>document.querySelector(q),V=(...x)=>new T.Vector3(...x);
const view=new T.WebGLRenderer({canvas:$('#screen'),antialias:true,alpha:true,powerPreference:'high-performance'});
const scene=new T.Scene(),camera=new T.PerspectiveCamera(33,1,.05,60);
$('#back').src=images[0];
const [atlas,extra]=await Promise.all(images.slice(1).map(async url=>{let i=new Image();i.src=url;await i.decode();return i}));
const mats={},textures={};
function texture(id){
 if(textures[id])return textures[id];
 const img=id>20?extra:atlas,n=id>20?2:5,w=img.width/n,k=id>20?id-21:id-1;
 const c=document.createElement('canvas');c.width=c.height=512;const cx=c.getContext('2d');
 cx.drawImage(img,k%n*w+3,Math.floor(k/n)*w+3,w-6,w-6,0,0,512,512);
 if(id===1){cx.globalAlpha=.44;cx.drawImage(extra,2,2,extra.width/2-5,extra.width/2-5,0,0,512,512)}
 const tex=new T.CanvasTexture(c);tex.colorSpace=T.SRGBColorSpace;tex.wrapS=tex.wrapT=T.MirroredRepeatWrapping;
 if(id===2)tex.repeat.set(3.2,1.9);if(id===6)tex.repeat.set(1,7);tex.anisotropy=4;return textures[id]=tex
}
function mat(color,id=0,shine=28){
 let key=[color,id,shine].join();
 if(!mats[key])mats[key]=new T.MeshPhongMaterial({color,map:id?texture(id):null,shininess:shine,specular:shine>45?0x525252:0x1e1a18});
 return mats[key]
}
function add(parent,obj,x=0,y=0,z=0){parent.add(obj);obj.position.set(x,y,z);return obj}
function group(p,...xyz){return add(p,new T.Group(),...xyz)}
function mesh(p,g,m,...xyz){return add(p,new T.Mesh(g,typeof m==='number'?mat(m):m),...xyz)}
const ball=new T.SphereGeometry(1,24,16),boxGeo=new T.BoxGeometry(),cyl=new T.CylinderGeometry(1,1,1,20);
function ell(p,m,x,y,z,w,h=w,d=w){const o=mesh(p,ball,m,x,y,z);o.scale.set(w,h,d);return o}
function box(p,m,x,y,z,w,h,d){let o=mesh(p,boxGeo,m,x,y,z);o.scale.set(w,h,d);return o}
function drum(p,m,x,y,z,r,h,r2=r){return mesh(p,new T.CylinderGeometry(r2,r,h,40),m,x,y,z)}
function link(o,a,b,r){const v=b.clone().sub(a);o.position.copy(a).lerp(b,.5);o.scale.set(r,v.length(),r);o.quaternion.setFromUnitVectors(V(0,1,0),v.normalize());return o}
function line(p,m,points,r,n=18){return mesh(p,new T.TubeGeometry(new T.CatmullRomCurve3(points.map(t=>V(...t))),n,r,8),m)}
function band(p,m,y,r,t){const o=mesh(p,new T.TorusGeometry(r,t,10,52),m,0,y,0);o.rotation.x=PI/2;return o}
const skin=mat(0xffe6d9,1,69),limb=mat(0xffe0d0,1,54),dark=0x451c16,white=mat(0xfff9ef,13),cord=mat(0xffffff,20),gold=mat(0xffda73,16,82),eyes=mat(0xfff9f0,0,66);
const gloves=[mat(0xffffff,4,65),mat(0xffffff,3,65)],silk=[mat(0xffffff,12,56),mat(0xffffff,5,56)],team=[0x147bf1,0xed222b];
lights();ringPrint();
const shadowCanvas=document.createElement('canvas');shadowCanvas.width=shadowCanvas.height=128;
const cx=shadowCanvas.getContext('2d'),sh=cx.createRadialGradient(64,64,2,64,64,64);
sh.addColorStop(0,'#1a0b03dd');sh.addColorStop(.52,'#1a0b0377');sh.addColorStop(1,'#1a0b0300');cx.fillStyle=sh;cx.fillRect(0,0,128,128);
const shadowTex=new T.CanvasTexture(shadowCanvas);
function shadow(w,d,opacity){let m=mesh(scene,new T.PlaneGeometry(w,d),new T.MeshBasicMaterial({map:shadowTex,transparent:true,opacity,depthWrite:false}));m.rotation.x=-PI/2;return m}
const R=rails.x,D=rails.z;
const matsOutside=group(scene);
const rubber=mat(0x30374c,2,7);
box(matsOutside,rubber,0,outsideFloor-.062,0,23,.12,18).receiveShadow=true;
for(const side of [-1,1]){
 box(matsOutside,team[side<0?0:1],side*5.36,outsideFloor,0,.065,.008,7);
 box(matsOutside,0xc0ad8e,0,outsideFloor,side*3.48,10.72,.008,.045)
}
matsOutside.visible=false;
const floorMat=mat(0xffffff,2,8);floorMat.bumpMap=floorMat.map;floorMat.bumpScale=.011;mesh(scene,model("Deck"),floorMat,0,-.076,0).receiveShadow=true;
box(scene,0x141d3a,0,-.4,0,9.78,.51,5.55);
for(let s of [-1,1]){
 for(let z of [-D,D]){
  drum(scene,mat(0xd0d0df,18),s*R,1,z,.088,2.1);
  mesh(scene,model("Pad"),mat(s<0?0x3576da:0xd33a39,14),s*R,1.09,z).castShadow=true;
  for(let i=0;i<3;i++)box(scene,white,s*R,1.45-i*.29,z+.173,.218,.048,.008).rotation.z=s*.37
 }
}
const ropes=[];
const masks={value:[new T.Vector2(),new T.Vector2()]};
for(let i=0;i<4;i++){
 let m=mat([0xda2423,0x276dce,0xffffff,0xdf2721][i]),y=.36+i*.473;
 for(const [x,z,len,angle] of [[0,-D,R*2,0],[-R,0,D*2,PI/2],[R,0,D*2,PI/2],[0,D,R*2,0]]){
  const g=group(scene,x,y,z);g.rotation.y=angle;
  const r=mesh(g,new T.CylinderGeometry(.044,.044,len,8,16),m);
  if(z>0){
   r.material=m.clone();r.material.transparent=true;r.material.depthWrite=false;
   r.material.onBeforeCompile=shader=>{
    shader.uniforms.boxerXY=masks;
    shader.fragmentShader='uniform vec2 boxerXY[2];\n'+shader.fragmentShader.replace('#include <opaque_fragment>',`
     vec2 ndc=-vViewPosition.xy/vViewPosition.z;
     float gap=min(abs(ndc.x-boxerXY[0].x),abs(ndc.x-boxerXY[1].x));
     diffuseColor.a*=mix(.12,.87,smoothstep(.062,.14,gap));
     #include <opaque_fragment>`)
   };
  }
  r.rotation.z=PI/2;
  const attr=r.geometry.attributes.position;
  ropes.push({g,y,x,z,len,attr,base:attr.array.slice(),deflect:0,speed:0,at:0})
 }
}
const fans=[];
for(let i=0;i<21;i++){
 const j=i%5,g=group(scene,(i-10)*.65,-.48-(i%3)*.07,-3.39-Math.cos(i*3)*.235);
 const pickle=j===2,bun=j===4,c=mat(0xffffff,pickle?7:j===0?8:j===1?11:bun?1:9);
 const fanBody=group(g);
 if(j<2){
  drum(fanBody,c,0,.62,0,.224,.98,.219);drum(fanBody,c,0,1.15,0,.156,.095);
  drum(fanBody,c,0,1.29,0,.082,.23,.014)
 }else{
  ell(fanBody,c,0,.644,0,.243,.57,.235);
  if(bun)for(const s of [-1,1])ell(fanBody,mat(0xffffff,9),s*.19,.591,-.025,.136,.48,.235)
 }
 const arms=[];
 for(let s of [-1,1]){
  ell(fanBody,eyes,s*.074,.87,.208,.056,.073,.039);ell(fanBody,dark,s*.074,.874,.246,.024,.036,.014);
  const a=group(fanBody,s*.176,.59,0);drum(a,c,0,.23,0,.032,.46);ell(a,white,0,.46,0,.069);arms.push(a)
 }
 ell(fanBody,0x491414,0,.676,.223,.099,.085,.029);ell(fanBody,0xff9a8d,0,.64,.244,.065,.028,.012);
 if(i%4===0){box(fanBody,mat(0xffffff,19),0,.742,.323,.269,.159,.131);ell(fanBody,0x252c39,0,.747,.416,.078)}
 const club=i<10?0:1;
 let flag,flash;
 if(i%4===0){
  flash=facePatch(fanBody,'#ecffff',.59,.59,0,.75,.51);
  flash.material.blending=T.AdditiveBlending
 }else if(i%3===0){
  flag=group(arms[club],0,.46,0);
  drum(flag,white,0,.315,0,.013,.73);
  const s=club?1:-1;
  box(flag,team[club],s*.21,.55,0,.42,.265,.022);
  for(let j of [-1,0,1])box(flag,white,s*.21+j*.088,.55,.013,.04,.16,.01).rotation.z=-.29
 }
 fans.push({g,fanBody,arms,i,club,flag,flash})
}
// Draw repeated crowd details in batches using the original animated transforms.
const spectatorBall=new T.SphereGeometry(1,12,8),batches=new Map();
for(const fan of fans)fan.g.traverse(o=>{
 if(!o.isMesh||o.geometry!==ball)return;
 if(!batches.has(o.material))batches.set(o.material,[]);
 batches.get(o.material).push(o);o.visible=false
});
const crowdDraws=Array.from(batches,([material,parts])=>{
 const inst=new T.InstancedMesh(spectatorBall,material,parts.length);
 inst.frustumCulled=false;inst.instanceMatrix.setUsage(T.DynamicDrawUsage);scene.add(inst);
 return {inst,parts}
});
function facePatch(p,hex,w,h,x,y,z){
 let cv=document.createElement('canvas');cv.width=cv.height=64;let c=cv.getContext('2d'),grad=c.createRadialGradient(32,32,1,32,32,32);
 grad.addColorStop(0,hex);grad.addColorStop(.54,hex+'bb');grad.addColorStop(1,hex+'00');c.fillStyle=grad;c.fillRect(0,0,64,64);
 let map=new T.CanvasTexture(cv);map.colorSpace=T.SRGBColorSpace;
 const o=mesh(p,new T.PlaneGeometry(w,h),new T.MeshBasicMaterial({map,transparent:true,depthWrite:false}),x,y,z);o.rotation.y=x*2;return o
}
function boxer(i){
 const knit=knitted(i),trunks=[];
 const begin=scene.children.length;
 const body=group(scene),head=group(body),shorts=group(scene),feet=[],arms=[],marks=[],pupils=[];
 const casing=mesh(body,model("Frank"),skin);
 const cap=group(body,0,1.88,0);cap.rotation.z=i?.31:-.29;
 drum(cap,limb,0,.079,0,.048,.161,.114);
 for(let k=0;k<6;k++)ell(cap,limb,.069*Math.cos(k*PI/3),.119,.069*Math.sin(k*PI/3),.051,.075,.05);
 band(cap,0xa33930,.063,.071,.022);
 const bandmat=i?mat(0xffe9e9,15):mat(0xffc92a,13),headband=group(body);
 drum(headband,bandmat,0,1.50,0,.475,.19,.477);
 for(const y of [1.409,1.59])band(headband,bandmat,y,.473,.012);
 const ribbon=group(body,0,1.5,-.436);
 ell(ribbon,bandmat,0,0,-.045,.108,.086,.091);
 for(const side of [-1,1]){
  const tail=group(ribbon);tail.rotation.y=side*.57;
  const path=[];
  for(let n=0;n<10;n++){
   const t=n/9;
   const y=.047*Math.sin(t*5)-.20*t+.078*side;
   path.push(-.063,y,-.55*t,.063,y-.095,-.55*t)
  }
  const geo=new T.BufferGeometry(),indices=[];
  for(let n=0;n<18;n+=2)indices.push(n,n+1,n+2,n+2,n+1,n+3);
  geo.setAttribute('position',new T.Float32BufferAttribute(path,3));geo.setIndex(indices);geo.computeVertexNormals();
  const fabric=mat(i?0xe42a34:0xffbb1d).clone();fabric.side=T.DoubleSide;
  mesh(tail,geo,fabric)
 }
 if(!i)line(headband,gold,Array.from({length:42},(_,j)=>{let a=j*.053-1.09;return [.483*Math.sin(a),1.5+.039*Math.cos(a*15),.483*Math.sin(a+PI/2)]}),.023,84);
 const patch=group(shorts,0,.725,-.457);
 box(patch,gloves[i],0,0,0,.25,.135,.021);
 for(let n=0;n<=i;n++)box(patch,white,(n-i*.5)*.064,0,-.013,.028,.093,.008).rotation.z=-.2;
 const mouth=group(head,0,.872,.441);
 ell(mouth,0x531217,0,0,0,.19,.081,.028);
 const teeth=ell(mouth,eyes,0,.021,.014,.163,.043,.025);
 const tongue=ell(mouth,0xd55958,0,-.039,.016,.083,.02,.018);
 const nose=group(head,0,1.02,.445),noses=[
  ell(nose,skin,0,0,.018,.078,.066,.07),
  ell(nose,0x3f7a1d,0,0,.025,.07,.082,.07),
  ell(nose,mat(0xea0918,0,90),0,.006,.083,.116,.106,.112),
  ell(nose,0xb27436,0,-.002,.02,.107,.081,.084)];
 ell(noses[2],0xffeee6,-.27,.4,.85,.19,.14,.07);
 noses.forEach((n,j)=>n.visible=!j);nose.position.z=.43;
 const bruises=[],cuts=[];
 for(const s of [-1,1]){
  const e=group(head,s*.161,1.17,.392);e.rotation.y=s*.29;
  ell(e,eyes,0,0,0,.146,.15,.076);
  const pupil=group(e,0,0,.067);
  ell(pupil,0x6a371c,0,0,0,.061,.079,.023);ell(pupil,0x190f0c,0,0,.017,.041,.059,.014);
  ell(pupil,0xffffff,-.017,.033,.031,.013);pupils.push(pupil);
  const brow=line(head,dark,[[-s*.119,-.051,.059],[0,.002,.071],[s*.128,.037,.026]],.027);
  brow.position.set(s*.161,1.296,.392);brow.rotation.y=s*.29;
  const socket=group(head,s*.165,1.16,.389);socket.rotation.y=s*.364;
  const flesh=new T.MeshPhongMaterial({color:0x852d44,shininess:26,specular:0x3e2732});
  const bag=ell(socket,flesh,0,-.099,.018,.162,.083,.082);
  bag.rotation.z=s*.085;
  const lid=ell(socket,flesh,0,.094,.019,.157,.075,.074);
  const crease=line(socket,0x53172c,[[-.128,-.053,.074],[0,-.022,.112],[.128,-.053,.074]],.007);
  marks.push({socket,e,brow,bag,lid,crease,flesh,swelling:0});
  bruises.push(bruise(head,s));
  const streak=group(head,s*.119,.817,.452);
  line(streak,0x961520,[[0,0,0],[s*.018,-.042,0],[s*.004,-.11,.005]],.009);ell(streak,0x961520,s*.004,-.11,.005,.014,.025,.013);cuts.push(streak);
  const leg=group(shorts,s*.197,.503,0);leg.rotation.z=s*.204;
  trunks.push(mesh(leg,model("Trunks"),knit));
  band(leg,silk[i],-.136,.235,.009);
  for(let k of [-1,1])box(leg,white,s*.233,0,k*.041,.021,.302,.048);
  const shoe=group(scene);
  ell(shoe,gloves[i],0,.109,.043,.129,.114,.226);
  ell(shoe,white,0,.041,.044,.133,.037,.232);
  drum(shoe,gloves[i],0,.171,-.039,.126,.189,.108);
  drum(shoe,white,0,.293,-.036,.094,.084);
  for(let k=0;k<4;k++)box(shoe,cord,0,.233-.015*k,.061+k*.027,.138,.011,.014).rotation.y=(k%2?1:-1)*.245;
  band(shoe,white,.257,.107,.008).position.z=-.039;
  band(shoe,gloves[i],.308,.094,.007).position.z=-.036;
  feet.push({shoe,s,skin:skinLimb(false),sh:shadow(.61,.76,.88)});
  const mitt=group(scene);
  mesh(mitt,model("Mitt"),gloves[i],0,0,.025).rotation.x=PI/2;
  ell(mitt,gloves[i],s*.111,-.078,.041,.103,.119,.133);
  for(const [z,r,h,m] of [[-.147,.144,.158,gloves[i]],[-.206,.14,.109,white],[-.268,.141,.02,gloves[i]]]){
   drum(mitt,m,0,0,z,r,h).rotation.x=PI/2
  }
  for(const z of [-.244,-.168]){
   const seam=band(mitt,white,0,.141,.005);seam.rotation.x=0;seam.position.z=z
  }
  arms.push({mitt,skin:skinLimb(true)})
 }
 drum(shorts,white,0,.72,0,.452,.171);
 for(let j=0;j<4;j++)band(shorts,white,.654+j*.044,.446,.016);
 box(shorts,white,0,.722,.451,.236,.13,.028);
 const stars=group(scene);
 for(let j=0;j<4;j++){
  const shape=new T.Shape();
  for(let k=0;k<10;k++){const a=k*.628,r=k%2?.054:.119;shape[k?'lineTo':'moveTo'](Math.sin(a)*r,Math.cos(a)*r)}
  mesh(stars,new T.ExtrudeGeometry(shape,{depth:.02,bevelEnabled:false}),gold,.49*Math.cos(j*PI/2),.069*Math.sin(j*PI/2),.49*Math.sin(j*PI/2))
 }
 const choice=variants(body,casing,cap);
 choice.potato=makePotato(body,shorts,i);choice.options.push(choice.potato.obj);
 choice.headband=headband;choice.patch=patch;
 for(const surface of [skin,limb,gloves[i],silk[i],bandmat,greens[1],greens[2]]){
  if(surface.userData.rim)continue;
  surface.userData.rim=true;
  surface.onBeforeCompile=shader=>{
   shader.fragmentShader=shader.fragmentShader.replace('#include <opaque_fragment>',`
    float edgeLight=pow(1.0-clamp(dot(normal,normalize(vViewPosition)),0.0,1.0),3.0);
    vec3 shine=mix(vec3(.12,.32,.72),vec3(.85,.34,.12),normal.x*.5+.5);
    outgoingLight+=shine*edgeLight*(.32+.37*normal.y);
    #include <opaque_fragment>`)
  };
 }
 for(const fabric of [silk[i],gloves[i],bandmat]){
  fabric.bumpMap=fabric.map;fabric.bumpScale=.009;
 }
 for(const o of scene.children.slice(begin))o.traverse(v=>{
  if(!v.isMesh||v.material.transparent||v.geometry===cyl)return;
  const g=v.geometry;
  if(!g.boundingSphere)g.computeBoundingSphere();
  v.castShadow=v.castShadow||g.boundingSphere.radius*Math.max(v.scale.x,v.scale.y,v.scale.z)>.115
 });
 for(const part of [...feet,...arms])part.skin.surface(limb);
 return {...choice,knit,trunks,body,head,shorts,feet,arms,marks,pupils,ribbon,mouth,teeth,tongue,nose,noses,bruises,cuts,stars,sh:shadow(2.35,1.22,.71)}
}
const dolls=[boxer(0),boxer(1)];
function drawFighter(a,now,dt){
 const m=dolls[a.i],flight=a.launch,over=flight?.over,fall=ease(a.down/(over?1.39:.67));
 const lift=flight?.lift||0;
 const ground=flight?.cleared?outsideFloor:0;
 const face=Math.atan2(a.dx,a.dz),intro=phase==='intro';
 const hook=a.attack?.hand===1,upper=a.attack?.hand===2;
 const turn=hook?.65*a.ext-.37*a.wind:upper?.37*a.ext-.24*a.wind:-.25*a.ext+.055*a.wind;
 const angle=face-a.dx*(intro?.89:.48)+.062*a.gait*Math.sin(a.walk)+a.tilt+turn;
 const spud=types[a.i]===3;
 const hipYaw=face-(spud?.23:.68)+turn*.55+.08*a.gait*Math.sin(a.walk+.6);
 if(spud)m.potato.belly.scale.y=.487+.015*Math.sin(now*5)+a.hit*.11;
 const root=V(a.x,lerp(a.y,.454,fall)+lift,a.z);
 const sideways=-(flight?.fx||0)*fall,depthFall=(flight?.fz||0)*fall;
 const lean=a.bend*(1-fall);
 m.body.position.copy(root);
 const slipX=(a.slipX||0)*(1-fall),slipZ=(a.slipZ||0)*(1-fall);
 m.body.rotation.set(a.dz*lean*.84+slipZ,angle,-a.dx*lean*.84-slipX,'ZXY');
 if(fall){
  const final=new T.Quaternion().setFromAxisAngle(V(flight.fz,0,-flight.fx),1.55)
    .multiply(new T.Quaternion().setFromAxisAngle(V(0,1,0),Math.atan2(-flight.fx,-flight.fz)+flight.spin*.32));
  m.body.quaternion.slerp(final,fall);
  m.body.rotateY((over?1.44:.76)*flight.spin*Math.sin(fall*PI));
 }
 m.shorts.position.set(a.x,a.y-.81-.31*fall+lift,a.z);m.shorts.rotation.set(depthFall*.46,hipYaw,sideways*.46,'ZXY');
 m.sh.position.set(a.x-sideways*.85,ground+.005,a.z+depthFall*.85);m.sh.scale.x=1+.8*fall;m.sh.rotation.order='YXZ';m.sh.rotation.y=flight?Math.atan2(-flight.fz,flight.fx):0;m.sh.material.opacity=.71/(1+1.6*(lift-ground));
 const since=now-(a.hurtAt??-5),fatigue=sat(1-a.energy/70)+.45*(1-a.hp/100);
 const pain=1-ease((since-.08)/.47),wince=1-ease((since-.085)/.14);
 const grunt=pain*(.72+.28*Math.sin(since*34)),breath=.5+.5*Math.sin(now*(5+fatigue*2));
 m.mouth.scale.set(1-.39*grunt-.12*fatigue+.08*a.wind,.88+.19*breath+1.31*grunt+.54*fatigue*breath+.45*fall,1);
 m.mouth.rotation.z=.085*a.wind+(a.hurtHand?1:-1)*.23*pain;
 m.teeth.scale.y=.043*(1-.64*grunt-.34*fatigue*breath);
 m.teeth.position.y=.021+.023*grunt;m.tongue.visible=grunt>.2||breath>.36||fall>.2;
 if(fighterVoice?.boxer===a&&audio.currentTime>=fighterVoice.start){
  const n=Math.floor((audio.currentTime-fighterVoice.start)*22050*fighterVoice.node.playbackRate.value);
  const samples=fighterVoice.node.buffer.getChannelData(0);
  let power=0;
  for(let k=n;k<Math.min(n+512,samples.length);k+=4)power+=samples[k]*samples[k];
  const jaw=sat(Math.sqrt(power/128)*6);
  m.mouth.scale.y=.57+1.66*jaw;m.teeth.position.y=.042;m.tongue.visible=true
 }
 const talk=sat((m.mouth.scale.y-.88)/1.3),blinkNow=ease((Math.cos(now*2.33+a.i*2)-.982)/.018);
 m.nose.position.y=(m.noseY??1.02)+.024*blinkNow+.016*pain-.022*talk;
 m.nose.scale.set(1+.16*talk-.08*blinkNow+.2*pain,1-.12*talk+.22*blinkNow,1+.1*talk);
 m.nose.rotation.z=.18*talk*Math.sin(now*23+a.i)+.12*pain*Math.sin(since*40);
 m.ribbon.rotation.x=.14*Math.sin(now*9)+a.gait*.39+.43*a.ext;
 m.beard.position.y=-.032*(m.mouth.scale.y-1);
 m.ribbon.rotation.y=.24*Math.sin(now*6)+.22*(a.vx*a.dz-a.vz*a.dx);
 m.head.rotation.y=.09*a.dx-.16*turn;
 m.head.rotation.x=.011*Math.sin(now*5)-.013*wince;
 if(a.strike===2&&!fall)m.body.rotateX(-.235*pain);
 m.head.rotation.z=a.s*a.hit*.57+.038*Math.sin(now*4)+a.tilt*.29;
 m.stars.visible=fall>.5||a.broken>0;
 m.stars.position.set(a.x-sideways*1.57,fall>.5?1.18+Math.cos(fall*1.55)*1.78:3.13,a.z+depthFall*1.57);m.stars.rotation.y=now*4;
 m.stars.position.y+=lift;
 for(let j=0;j<2;j++){
  const s=j===0?-1:1,leg=m.feet[j],f=a.feet[j];
  m.pupils[j].position.x=a.dx*.035;m.pupils[j].position.y=a.down?.045:a.hit?-.023:0;
  const trauma=a.damage[j]+a.damage[1-j]*.31;
  const mark=m.marks[j];
  const target=sat((trauma-.88)/5.2);
  const dtFace=now-(mark.last??now);
  mark.last=now;
  mark.swelling=target===0?0:lerp(mark.swelling,target,1-Math.exp(-dtFace*4));
  const swell=mark.swelling,blink=ease((Math.cos(now*2.33+a.i*2)-.982)/.018);
  const open=sat(1-.60*swell-.20*a.guard-.11*fatigue-.14*a.wind-.87*wince-.91*blink-.88*fall,.065,1);
  mark.e.scale.y=open;mark.e.position.y=1.17+.017*swell;
  mark.brow.position.y=1.273+.028*open+.046*pain-.026*a.wind;
  mark.brow.rotation.z=s*(.17*a.guard-.56*pain-.28*fatigue+.17*a.ext);
  mark.socket.visible=swell>.025;
  mark.flesh.color.setRGB(.35-.22*swell,.045-.022*swell,.052+.045*swell);
  mark.bag.scale.set(.159+.029*swell,.079*swell,.038+.038*swell);
  mark.bag.position.y=-.125+.052*swell;
  mark.lid.scale.set(.158,.055*swell,.028+.033*swell);
  mark.lid.position.y=.142-.044*swell;
  mark.crease.visible=swell>.71;mark.crease.position.y=-.018*(1-swell);mark.crease.position.z=-.03;
  m.bruises[j].material.opacity=sat((trauma-.83)*.28,0,.95);
  m.bruises[j].scale.setScalar(.78+.36*sat(trauma/5));
  m.cuts[j].scale.y=.61+.88*sat((a.received-5)/4)+.04*Math.sin(now*6);
  m.cuts[j].visible=a.received>=5+j*2;
  const foot=V(f.x,f.up,f.z);
  if(flight){
   const k=ease(a.down/.32);
   foot.lerp(V(a.x-.51*flight.fx+s*.26*flight.fz,.13+.38*Math.sin(PI*fall)+s*.1*Math.sin(2*PI*fall),a.z-.51*flight.fz-s*.26*flight.fx),k);
   foot.y+=lift
  }
  leg.shoe.position.copy(foot);leg.shoe.rotation.set(-f.up*1.3,face-.22+.27*s+.38*a.ext*(j?0:1),sideways*1.07);
  leg.sh.position.set(foot.x,ground+.011,foot.z);leg.sh.material.opacity=(.86-f.up*2.7)/(1+3*(lift-ground));
  const hip=V(a.x+.205*s*Math.cos(hipYaw),a.y-.106-.37*fall+lift,a.z-.205*s*Math.sin(hipYaw));
  const ankle=foot.clone().add(V(0,.255,-.035).applyQuaternion(leg.shoe.quaternion));
  const knee=hip.clone().lerp(ankle,.53).add(V(a.dx*.115*(1-fall),.028,a.dz*.115*(1-fall)));
  leg.skin.deform(hip,hip.clone().lerp(knee,.38),knee,ankle,spud?1.08:1);
  const arm=m.arms[j],p=a.fists[j],active=!!a.attack&&Number(a.attack.hand!==0)===j;
  const width=spud?.538:.418;
  const liftArm=active&&hook?sat(a.wind*.75+a.ext):0;
  const twist=turn*s*width;
  const shoulder=V(a.x-a.dz*s*width*Math.cos(turn)+a.dx*(a.bend*.48+twist),a.y+.56+(active?.19*a.ext:0)+liftArm*.16,a.z+a.dx*s*width*Math.cos(turn)+a.dz*(a.bend*.48+twist));
  shoulder.x+=.56*Math.sin(slipX);shoulder.z+=.56*Math.sin(slipZ);
  shoulder.lerp(V(a.x-sideways*.59+s*depthFall*.278,.54,a.z+depthFall*.59+s*sideways*.278),fall);
  shoulder.y+=lift;
  const glove=V(p.x,p.y,p.z).lerp(V(sat(a.x-sideways*(j?.32:1.04)+s*depthFall*.66,-4.37,4.37),.231,sat(a.z+depthFall*(j?.32:1.04)+s*sideways*.69,-2.32,2.32)),fall);
  if(over){
   const arc=Math.sin(PI*fall);
   glove.copy(shoulder).add(V(s*flight.fz*(.41+.38*arc)+flight.fx*(j?-.28:.44),-.31+.77*arc,-s*flight.fx*(.41+.38*arc)+flight.fz*(j?-.28:.44)))
  }
  if(!over)glove.y+=lift;
  const axis=glove.clone().sub(shoulder).normalize();
  const wrist=glove.clone().addScaledVector(axis,-.216);
  const center=shoulder.clone().lerp(wrist,.49);
  const pole=V(-a.dz*s*.76-a.dx*.48,-1,a.dx*s*.76-a.dz*.48);
  if(liftArm)pole.lerp(V(-a.dz,.22,a.dx),liftArm);
  if(active&&upper)pole.lerp(V(-a.dx*.27,-1,-a.dz*.27),sat(a.wind+a.ext));
  pole.addScaledVector(axis,-pole.dot(axis)).normalize();
  const bend=Math.sqrt(Math.max(.003,.506**2-shoulder.distanceToSquared(wrist)*.25));
  center.addScaledVector(pole,bend*(1-fall));center.y=Math.max(ground+.126,center.y);
  arm.mitt.position.copy(glove);
  const aim=glove.clone().sub(center).normalize();
  const inside=V(a.x+a.dx*a.bend*.4-sideways*.58,shoulder.y-.055,a.z+a.dz*a.bend*.4+depthFall*.58);
  const base=shoulder.clone().lerp(inside,.44);
  const joint=shoulder.clone().lerp(inside,-.105);
  const cuff=glove.clone().addScaledVector(aim,-.17);
  arm.skin.deform(base,joint,center,cuff,spud?1.16:1);
  if(spud)moveTuft(m,j,a,shoulder,center,dt);
  arm.mitt.quaternion.setFromUnitVectors(V(0,0,1),aim);
  arm.mitt.rotateZ(s*.54+(active&&upper?-1.42*a.ext:liftArm*.62));arm.mitt.scale.setScalar(1.09+(active?a.ext*.05:0))
 }
}
const drops=[],blink=new T.MeshBasicMaterial({color:0xffffff}),splash=new T.MeshBasicMaterial({color:0xc9f5ff,transparent:true,opacity:.94});
function spray(a,p,hard,block){
 const origin=block?V(p.x,p.y,p.z):V(a.head.x+a.dx*.26,a.y+.866,a.head.z+a.dz*.31);
 for(let i=0;i<(block?6:hard?42:16);i++){
  const m=mesh(scene,ball,i%3?splash:blink);m.position.copy(origin);
  const size=.007+Math.random()*(hard?.019:.012);m.scale.set(size,size,size*(1.5+Math.random()*1.6));
  drops.push({m,v:V((Math.random()-.5)*5.8-a.dx*(hard?4.95:1.55),.59+Math.random()*3.39,(Math.random()-.5)*4.3-a.dz*(hard?4.95:1.55)),life:(hard?.49:.29)+Math.random()*.28})
 }
}
function animateScene(dt,now,players,focus,shake,cheer){
 const flying=players.find(p=>p.launch?.over),out=flying?.launch;
 matsOutside.visible=!!out;
 for(const a of players)drawFighter(a,now,dt);

 for(let j=drops.length-1;j>=0;j--){
  const q=drops[j];q.v.y-=dt*10.8;q.m.position.addScaledVector(q.v,dt);
  q.m.quaternion.setFromUnitVectors(V(0,0,1),q.v.clone().normalize());
  if((q.life-=dt)<.124)q.m.scale.multiplyScalar(Math.exp(-dt*14));
  if(q.life<0||q.m.position.y<0){scene.remove(q.m);drops.splice(j,1)}
 }
 for(const {g,fanBody,arms,i,club,flag,flash} of fans){
  const retreat=out&&out.dz<0?ease(flying.down/.78)*ease((2.7-Math.abs(g.position.x-flying.x-out.dx*1.55))/1.8):0;
  fanBody.position.z=-5.3*retreat;
  const rally=sat(1.35-(now-players[club].lastHit));
  const u=now*(5+i%5)+i*4.52,excitement=.136+.43*cheer+.59*rally;
  if(flash)flash.visible=cheer>.3&&Math.sin(now*13+i*5)>.96;
  if(flag)flag.rotation.z=(club?1:-1)*.84+Math.sin(u)*.27;
  fanBody.position.y=Math.max(0,Math.sin(u*.75))*(.061+excitement*.32);
  fanBody.rotation.z=.088*Math.sin(u*.61);
  fanBody.rotation.y=.126*Math.cos(u*.57)+(focus.x-g.position.x)*.075;
  arms.forEach((v,j)=>v.rotation.z=(j?-1:1)*(.79-.36*rally+(.34+excitement*.28)*Math.sin(u+j)))
 }
 for(const {g} of fans)g.updateMatrixWorld(true);
 for(const {inst,parts} of crowdDraws){
  for(let i=0;i<parts.length;i++)inst.setMatrixAt(i,parts[i].matrixWorld);
  inst.instanceMatrix.needsUpdate=true
 }
 for(const r of ropes){
  let load=0;
  for(const p of players){
   const gap=r.x?X-Math.sign(r.x)*p.x:Z-Math.sign(r.z)*p.z;
   if(p.launch?.over&&(gap<-.46||p.launch.lift>1.3))continue;
   const pressure=sat(1-gap/.21)*(.105+.11*sat(p.hit*6));
   if(pressure>load){load=pressure;r.at=sat(r.x?p.z:-p.x,-r.len*.47,r.len*.47)}
  }
  if(!load&&Math.abs(r.deflect)+Math.abs(r.speed)<.00025)continue;
  for(let t=0;t<dt;t+=DT){
   const d=Math.min(dt-t,DT);
   r.speed+=((load-r.deflect)*288-10*r.speed)*d;r.deflect+=r.speed*d
  }
  for(let j=0;j<r.attr.count;j++){
   const u=r.base[3*j+1],half=r.len/2;
   const w=u<r.at?(half+u)/(half+r.at):(half-u)/(half-r.at);
   r.attr.setZ(j,r.base[3*j+2]+Math.sign(r.x||r.z)*w*r.deflect)
  }
  r.attr.needsUpdate=true
 }
 const [a,b]=players,down=a.down?a:b,ko=ease(down.down/.6);
 const cx=(a.x+b.x)*.5+ko*(down.launch?.fx||0)*.62,cz=(a.z+b.z)*.5+ko*(down.launch?.fz||0)*.94;
 const depth=Math.abs(a.z-b.z);
 const distance=Math.max(7.43+.75*depth,((Math.abs(a.x-b.x)*.5+1.42+Math.max(a.down,b.down)*.36)/Math.max(.25,camera.aspect*Math.tan(camera.fov*PI/360)))+depth*.45);
 let f=1-Math.exp(-dt*9);
 focus.x=lerp(focus.x,cx,f);focus.z=lerp(focus.z,cz,f);focus.d=lerp(focus.d,distance,f);
 const alignment=ease(1-Math.abs(a.x-b.x)/2.05);
 focus.pitch=lerp(focus.pitch??.27,.27+.44*alignment+.044*depth+.18*ko,1-Math.exp(-dt*7));
 focus.extra=lerp(focus.extra||0,out?1.85+Math.max(0,out.lift)*.7+depth*.23:0,f);
 focus.height=lerp(focus.height??1.52,out?1.43+out.lift*.62-.42*ko:1.52,f);
 const boom=focus.d*(1-.053*alignment)+1.28*ko+focus.extra+.49+(out?depth*.21:0);
 const h=focus.height+boom*Math.sin(focus.pitch);
 camera.position.set(focus.x+Math.sin(now*147)*shake,h+Math.cos(now*132)*shake,focus.z+boom*Math.cos(focus.pitch));
 camera.lookAt(focus.x,focus.height,focus.z);camera.updateMatrixWorld();
 for(const p of players){
  const v=V(p.x,1.4,p.z).applyMatrix4(camera.matrixWorldInverse);
  masks.value[p.i].set(-v.x/v.z,-v.y/v.z)
 }
 view.render(scene,camera)
}
