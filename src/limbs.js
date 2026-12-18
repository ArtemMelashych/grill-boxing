// Sweep a single tapered skin along the articulated centre line.
// The transported frame keeps the texture aligned through a bent knee or elbow.
function skinLimb(isArm){
 const rows=32,sides=20,n=(rows+1)*(sides+1);
 const geometry=new T.BufferGeometry(),indices=[];
 const coords=new T.BufferAttribute(new Float32Array(n*3),3).setUsage(T.DynamicDrawUsage);
 const uv=new T.BufferAttribute(new Float32Array(n*2),2);
 const tint=new T.BufferAttribute(new Float32Array(n*3),3);
 const points=Array.from({length:rows+1},()=>V());
 for(let i=0;i<=rows;i++)for(let j=0;j<=sides;j++){
  const index=i*(sides+1)+j,next=index+sides+1;
  uv.setXY(index,j/sides,1-i/rows);
  const c=.7+.3*Math.min(1,i/7,(rows-i)/6);
  tint.setXYZ(index,c,c,c);
  if(i<rows&&j<sides)indices.push(index,index+1,next,next,index+1,next+1)
 }
 geometry.setAttribute('position',coords);geometry.setAttribute('uv',uv);geometry.setAttribute('color',tint);geometry.setIndex(indices);
 const node=mesh(scene,geometry,limb);
 node.frustumCulled=false;node.castShadow=true;
 const cache=new Map();
 function surface(material){
  if(!cache.has(material)){
   const custom=material.clone();custom.vertexColors=true;custom.onBeforeCompile=material.onBeforeCompile;
   cache.set(material,custom)
  }
  node.material=cache.get(material)
 }
 const normal=V(0,0,1),anchor=normal.clone(),tangent=V(),axis=V(),p=V();
 function deform(start,root,pivot,end,size){
  normal.copy(anchor);
  const entry=root.clone().lerp(pivot,.58),exit=end.clone().lerp(pivot,.57);
  const a=root.clone().lerp(pivot,.23);
  for(let i=0;i<=rows;i++){
   let t;
   if(i<=10){
    t=i/10;
    points[i].copy(start).multiplyScalar((1-t)**3).addScaledVector(root,3*t*(1-t)**2).addScaledVector(a,3*t*t*(1-t)).addScaledVector(entry,t**3);
   }else if(i<=22){
    t=(i-10)/12;
    points[i].copy(entry).multiplyScalar((1-t)**2).addScaledVector(pivot,2*t*(1-t)).addScaledVector(exit,t*t)
   }else points[i].copy(exit).lerp(end,(i-22)/10)
  }
  for(let i=0;i<=rows;i++){
   tangent.subVectors(points[Math.min(rows,i+1)],points[Math.max(0,i-1)]).normalize();
   if(Math.abs(normal.dot(tangent))>.97)normal.set(Math.abs(tangent.x)<.8?1:0,Math.abs(tangent.x)<.8?0:1,0);
   normal.addScaledVector(tangent,-normal.dot(tangent)).normalize();
   if(i===0)anchor.copy(normal);
   axis.crossVectors(tangent,normal);
   const t=i/rows;
   const radius=size*(isArm?
     .081+.043*Math.exp(-((t-.155)**2)/.024)+.014*Math.exp(-((t-.71)**2)/.016):
     .083+.051*(1-ease(t*1.72))+.016*Math.sin(t*PI)**2);
   for(let j=0;j<=sides;j++){
    const angle=j*2*PI/sides;
    p.copy(points[i]).addScaledVector(normal,radius*Math.cos(angle)).addScaledVector(axis,radius*Math.sin(angle));
    coords.setXYZ(i*(sides+1)+j,p.x,p.y,p.z)
   }
  }
  coords.needsUpdate=true;geometry.computeVertexNormals();
  const normals=geometry.attributes.normal;
  for(let i=0;i<=rows;i++){
   const k=i*(sides+1);
   p.fromBufferAttribute(normals,k).add(axis.fromBufferAttribute(normals,k+sides)).normalize();
   for(const offset of [0,sides])normals.setXYZ(k+offset,p.x,p.y,p.z)
  }
 }
 return {node,surface,deform}
}
