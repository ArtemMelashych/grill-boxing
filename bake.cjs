// Offline conversion of the original procedural meshes. Run from repository root.
const fs=require('fs'), path=require('path');
const src=path.resolve('src'), read=f=>fs.readFileSync(path.join(src,f),'utf8');
const {chromium}=require('playwright-core');
const bundle=require('esbuild').buildSync({stdin:{resolveDir:src,contents:`
import * as T from 'three';
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js';
import {mergeGeometries} from 'three/addons/utils/BufferGeometryUtils.js';
window.bake=async (sourceMeshes,images)=>{
let seed=11213;Math.random=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296);
${['physics.js','detail.js','winter.js','limbs.js','arena.js'].map(read).join('\n').split('function drawFighter')[0].replace('1,24,16','1,12,8').replace('1,1,1,20','1,1,1,12').replace('r,h,40','r,h,16').replace('10,52','6,28')}
const pack=new T.Scene(), cache=new Map();
function part(name,root,skip=[],parent=pack,keep=false){
 const out=new T.Group();out.name=name;parent.add(out);
 if(keep){out.position.copy(root.position);out.quaternion.copy(root.quaternion);out.scale.copy(root.scale)}
 root.updateWorldMatrix(true,true);
 const inv=root.matrixWorld.clone().invert(), groups=new Map();
 function visit(o){
  if(skip.includes(o)||!o.visible)return;
  if(o.isMesh){
   let g=o.geometry.clone().applyMatrix4(new T.Matrix4().multiplyMatrices(inv,o.matrixWorld));
   if(!g.index)g.setIndex(Array.from({length:g.attributes.position.count},(_,i)=>i));
   if(!g.attributes.uv)g.setAttribute('uv',new T.BufferAttribute(new Float32Array(g.attributes.position.count*2),2));
   if(!groups.has(o.material))groups.set(o.material,[]);
   groups.get(o.material).push(g)
  }
  o.children.forEach(visit)
 }
 visit(root);
 for(const [m,gs] of groups){
  if(!cache.has(m))cache.set(m,new T.MeshStandardMaterial({color:m.color,map:m.map,transparent:m.transparent,side:m.side,roughness:m.shininess>45?.39:.73}));
  out.add(new T.Mesh(mergeGeometries(gs),cache.get(m)))
 }
 return out
}
for(const {parts} of crowdDraws)for(const o of parts)o.visible=true;
for(const f of fans){
 const p=part('Fan'+f.i,f.g,[...f.arms,f.flash],pack,true);
 f.arms.forEach((v,j)=>part('Wave'+f.i+'x'+j,v,[],p,true));
 if(f.flash)part('Flash'+f.i,f.flash,[],p,true)
}
const ring=group(pack);ring.name='Ring';
for(const o of scene.children.slice(0,scene.children.indexOf(ropes[0].g))){
 if(o===matsOutside){o.visible=true;part('Outside',o);continue}
 if(o.isMesh)part('Deck'+ring.children.length,o,[],ring,true)
}
for(let i=0;i<2;i++){
 const m=dolls[i];
 for(let k=0;k<3;k++){
  selectModel(i,k);
  let id='P'+i+'K'+k;
  const body=part(id,m.body,[m.head,m.ribbon,m.beard]);
  if(k!==1)part('Ribbon'+id,m.ribbon,[],body,true);
  else part('Beard'+id,m.beard,[],body,true);
  const head=group(body);head.name='Face'+id;
  for(const name of ['mouth','nose'])part(name+id,m[name],[],head,true);
  m.marks.forEach((mark,j)=>{
   for(const name of ['e','brow','socket'])part(name+j+id,mark[name],[],head,true);
   part('cut'+j+id,m.cuts[j],[],head,true);
   part('bruise'+j+id,m.bruises[j],[],head,true)
  });
  part('Shorts'+id,m.shorts);
  if(!i)part('Skin'+k,new T.Mesh(ball,k?vegetable(k):limb))
 }
 for(let j=0;j<2;j++){
  part('Glove'+i+j,m.arms[j].mitt);part('Boot'+i+j,m.feet[j].shoe)
 }
 if(!i){part('Stars',m.stars);part('Shade',m.sh)}
}
const data=await new GLTFExporter().parseAsync(pack,{binary:true,maxTextureSize:1024});
return await new Promise(done=>{const r=new FileReader();r.onload=()=>done(r.result.split(',')[1]);r.readAsDataURL(new Blob([data]))})
}`},bundle:true,write:false}).outputFiles[0].text;
(async()=>{
 const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']});
 try{
 const page=await browser.newPage();
 page.on('pageerror',e=>console.log(e.message));
 await page.setContent('<canvas id="screen"></canvas><img id="back">');
 await page.addScriptTag({content:bundle});
 const data=await page.evaluate(args=>window.bake(...args),[JSON.parse(read('meshes.json')),['stands.png','atlas.jpg','materials.png'].map(f=>'data:image/'+(f.endsWith('png')?'png':'jpeg')+';base64,'+fs.readFileSync(path.join(src,f)).toString('base64'))]);
 fs.writeFileSync('mobile/boxing.glb',Buffer.from(data,'base64'));
 }finally{await browser.close()}
})();