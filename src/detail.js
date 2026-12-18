const shapes={},types=[0,0],greens=[];
function model(key){
 if(shapes[key])return shapes[key];
 const [pos,idx]=sourceMeshes[key],g=new T.BufferGeometry(),uv=[];
 for(let i=0;i<pos.length;i+=3){
  let [x,y,z]=pos.slice(i,i+3);
  uv.push(key==='Deck'?x/9.78+.5:key==='Pad'?x/.35+.5:Math.atan2(x,z)/(2*PI)+.5,key==='Deck'?.5-z/5.55:key==='Trunks'?y*3+.5:key==='Mitt'?y*2+.5:y*.51)
 }
 g.setAttribute('position',new T.Float32BufferAttribute(pos,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(idx);g.computeVertexNormals();return shapes[key]=g
}
function vegetable(kind){
 if(greens[kind])return greens[kind];
 const cv=document.createElement('canvas');cv.width=512;cv.height=768;
 const c=cv.getContext('2d'),buf=c.createImageData(512,768);
 for(let y=0;y<768;y++)for(let x=0;x<512;x++){
  const a=x*PI/256,n=Math.sin(a*(kind===1?10:8)+y*.003)+.31*Math.sin(a*37+y*.009)+.22*Math.sin(91*a+Math.sin(y*.04)),v=n*15+Math.random()*18+Math.cos(y*.008)*8;
  buf.data.set(kind===1?[57+v,118+v*1.35,14+v*.45,255]:[159+v,189+v,62+v,255],(y*512+x)*4)
 }
 c.putImageData(buf,0,0);
 for(let j=0;j<3200;j++){c.fillStyle=j%3?'#fff5b845':'#40591448';c.beginPath();c.ellipse(Math.random()*512,Math.random()*768,.4+Math.random()*1.7,1+Math.random()*3,0,0,PI*2);c.fill()}
 const map=new T.CanvasTexture(cv);map.colorSpace=T.SRGBColorSpace;
 return greens[kind]=new T.MeshPhongMaterial({map,bumpMap:map,bumpScale:.012,shininess:47,specular:0x555344})
}
function variants(body,casing,cap){
 const options=[cap];let beard;
 for(let k=1;k<=2;k++){
  const obj=group(body);obj.visible=false;options.push(obj);
  const c=vegetable(k);
  const shell=mesh(obj,model(k===1?'Pickle':'Squash'),c);
  if(k===1){
   shell.geometry=shell.geometry.clone();
   const pos=shell.geometry.attributes.position;
   for(let j=0;j<pos.count;j++)if(pos.getY(j)>1.51)pos.setY(j,1.51+(pos.getY(j)-1.51)*.21);
   shell.geometry.computeVertexNormals();
   for(let j=0;j<105;j++){
    const a=2.4*j,y=.14+1.6*((j*73)%107)/107;
    if(Math.cos(a)>.46&&y>.72||y>1.38)continue;
    const r=(.39+.056*ease(y/.85)-.12*ease((y-1.51)/.33))*(1+.015*Math.cos(a*10+y*.8));
    ell(obj,c,r*Math.sin(a),y,r*Math.cos(a),.024,.029,.024)
   }
   beard=santa(obj)
  }else{
   for(let j=0;j<8;j++){
    const a=j*PI/4,v=group(obj,0,1.78,0);v.rotation.y=a;
    ell(v,0x597c23,0,0,.11,.057,.044,.14).rotation.x=.32
   }
   drum(obj,0x617c29,0,1.91,0,.127,.234,.068);
   drum(obj,0xe2db8b,0,2.03,0,.069,.012);
   reindeer(obj)
  }
 }
 return {options,casing,beard}
}
function selectModel(i,k){
 const m=dolls[i];types[i]=k;m.casing.visible=k===0;m.options.forEach((v,j)=>v.visible=j===k);
 m.ribbon.visible=k!==1&&k!==3;
 m.potato.tag.visible=k===3;m.patch.visible=m.headband.visible=k!==3;
 m.body.scale.y=k===3?.79:1;
 m.shorts.scale.set(k===3?1.19:1,1,k===3?1.19:1);
 for(const part of m.trunks)part.material=k?silk[i]:m.knit;
 m.mouth.position.z=k===2?.478:.449;
 m.noses.forEach((n,j)=>n.visible=j===k);m.nose.position.z=k===2?.445:k===3?.444:k===1?.47:.43;m.noseY=k===1?1.085:1.02;
 for(const mark of m.bruises)mark.position.z=k===2?.424:.41;
 for(const cut of m.cuts)cut.position.z=k===2?.49:.457;
 for(const part of [...m.arms,...m.feet])part.skin.surface(k===3?m.potato.peel:k?vegetable(k):limb)
}
function ringPrint(){
 const cv=document.createElement('canvas');cv.width=2048;cv.height=1162;
 const c=cv.getContext('2d');c.translate(1024,581);
 c.strokeStyle='#391d194a';c.lineWidth=7;c.strokeRect(-920,-493,1840,986);
 for(const r of [376,353,284]){c.beginPath();c.arc(0,0,r,0,2*PI);c.stroke()}
 c.fillStyle='#42252066';c.textAlign='center';c.font='italic 1000 134px Arial';c.fillText('ГРИЛЬ',0,-8);c.fillText('БОКС',0,114);
 c.font='900 58px Arial';c.fillText('★  ★  ★',0,-152);c.fillText('★  ★  ★',0,207);
 for(let s of [-1,1]){
  c.fillStyle=s<0?'#154ab183':'#bd182279';
  for(let z of [-1,1]){c.beginPath();c.moveTo(s*1000,z*531);c.lineTo(s*670,z*531);c.lineTo(s*1000,z*212);c.fill()}
 }
 const map=new T.CanvasTexture(cv);map.colorSpace=T.SRGBColorSpace;map.anisotropy=8;
 mesh(scene,new T.PlaneGeometry(9.78,5.55),new T.MeshBasicMaterial({map,transparent:true,depthWrite:false}),0,.002,0).rotation.x=-PI/2
}
function lights(){
 view.shadowMap.enabled=true;view.shadowMap.type=T.PCFSoftShadowMap;
 const key=add(scene,new T.DirectionalLight(0xffeed9,1.56),-3,9,3);
 key.castShadow=true;key.shadow.mapSize.set(1024,1024);
 Object.assign(key.shadow.camera,{left:-6,right:6,top:5,bottom:-5,near:.1,far:23});key.shadow.camera.updateProjectionMatrix();key.shadow.normalBias=.018;key.shadow.bias=-.0002;
 add(scene,new T.HemisphereLight(0xfffaf3,0xffccb3,.8));
 add(scene,new T.DirectionalLight(0xfff9eb,.68),1,1,6);
 for(let s of [-1,1]){
  const lamp=add(scene,new T.SpotLight(s<0?0x79baff:0xff7c56,44,12,.92,.78),s*3.7,4.1,-3.3);
  lamp.target=add(scene,new T.Object3D(),s*1.25,1.26,0)
 }
 add(scene,new T.SpotLight(0xfff5dc,62,12,.78,.9),0,6.7,-.8)
}
function bruise(p,s){
 const o=facePatch(p,'#45213c',.355,.246,s*.211,1.023,.407);
 const map=o.material.map,c=map.image.getContext('2d');
 c.clearRect(0,0,64,64);
 for(let j=0;j<52;j++){
  const x=32+(Math.random()-.5)*35,y=31+(Math.random()-.5)*19,r=4+Math.random()*12;
  const g=c.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,j%4?'#30143b88':'#9e191d8a');g.addColorStop(1,'#75253900');
  c.fillStyle=g;c.fillRect(x-r,y-r,r*2,r*2)
 }
 map.needsUpdate=true;return o
}
